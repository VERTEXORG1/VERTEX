:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V089__nombres_claros.sql   (F07: nombres claros; ESCRITA, SIN EJECUTAR)
-- Ejecutar solo en la base v2 (VERTEX_DEMO / VERTEX_V2) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V089__nombres_claros.sql
-- Despues: powershell -File database\scripts\aplicar_funciones_vistas_y_procedimientos.ps1 -Base <BASE> (crea funciones, vistas y procedimientos con los nombres nuevos).
-- Fuente: docs/fases/F07_implementacion/nombres/equivalencias.csv (276 filas, con las 2 vistas de V058/V080 añadidas el 18/12) + la SEQUENCE v2.ProduccionLoteConsecutivo -> produccion.ConsecutivoLote.
-- QUE HACE (una sola transaccion, XACT_ABORT, TRY/CATCH con ROLLBACK; idempotente: lo ya movido no se repite):
--   1. Guardas: cada tabla existe con el nombre viejo o el nuevo; sin SCHEMABINDING en lo que se borra; sin DEFAULT/CHECK/columna calculada
--      que dependa de un objeto dbo que se borra; sin tipos de usuario en v2.
--   2. CREATE SCHEMA de los 10 esquemas (AUTHORIZATION dbo).
--   3. Captura ANTES de mover: permisos por objeto de las tablas/SEQUENCE (ALTER SCHEMA TRANSFER los borra), permisos de los objetos dbo que se
--      borran (se pasan a nivel de esquema nuevo) y la definicion de los disparadores de v2.
--   4. DROP de vistas, funciones y procedimientos viejos (dbo.*_v2 y los 3 BORRAR). Se recrean con aplicar_funciones_vistas_y_procedimientos.ps1.
--   5. DROP de los disparadores de v2; ALTER SCHEMA TRANSFER de las 68 tablas + la SEQUENCE a su esquema nuevo y sp_rename si cambia el nombre.
--      Las FK, indices, PK, DEFAULT y CHECK viajan solos (conservan su nombre).
--   6. Crea sistema.modo_demo_activo (antes dbo.fn_vx_modo_demo_v2; solo la usan los disparadores) y recrea los disparadores con los nombres
--      nuevos (TR_v2_X -> TR_X, en el esquema de su tabla), reemplazando en su texto cada nombre viejo por el nuevo.
--   7. Permisos: a cada esquema nuevo se le copian los permisos de esquema que hoy tienen v2 y dbo (app_demo_user: EXECUTE/SELECT y los DENY de
--      escritura; vertex_retencion, etc.), mas los de objeto que tenian los dbo borrados; se reponen los de objeto de las tablas.
--   8. Comprobacion final (solo lectura): nada propio queda en v2 ni en dbo con nombre viejo; conteos por esquema.
--   El esquema v2 queda vacio y SIN borrar (se retira despues, con un «sí»).
-- Los procedimientos con GRANT EXECUTE por objeto a vertex_retencion: lo repone aplicar_funciones_vistas_y_procedimientos.ps1 (grant puntual a retencion.comparar_restauracion; los de objeto NO se copian al esquema).
-- REVERSA: restaurar el respaldo .bak previo (no hay reversa manual).
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

CREATE TABLE #map (  -- COLLATE DATABASE_DEFAULT: tempdb tiene otra intercalacion (Msg 468 en el ensayo del 18/12)
  tipo NVARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL, esq_viejo SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, nom_viejo SYSNAME COLLATE DATABASE_DEFAULT NOT NULL,
  esq_nuevo SYSNAME COLLATE DATABASE_DEFAULT NULL, nom_nuevo SYSNAME COLLATE DATABASE_DEFAULT NULL,
  clave_vieja AS (esq_viejo + N'.' + nom_viejo),
  clave_q AS (QUOTENAME(esq_viejo) + N'.' + QUOTENAME(nom_viejo)));
INSERT INTO #map (tipo, esq_viejo, nom_viejo, esq_nuevo, nom_nuevo) VALUES
  (N'vista',N'dbo',N'CortesEnergia_v2',N'energia',N'CortesEnergiaPlanta'),
  (N'vista',N'dbo',N'EquiposCero_v2',N'planta',N'EquiposCero'),
  (N'vista',N'dbo',N'PerfilRegistroVariables_v2',N'red',N'PerfilRegistroVariables'),
  (N'vista',N'dbo',N'PerfilesRegistros_v2',N'red',N'PerfilesRegistros'),
  (N'vista',N'dbo',N'UbicacionesEquipo_v2',N'planta',N'MovimientosEquipoUbicacion'),
  (N'vista',N'dbo',N'ZonasPlanta_v2',NULL,NULL),
  (N'vista',N'v2',N'vw_ProduccionLoteMes',N'produccion',N'LoteMes'),
  (N'vista',N'v2',N'vw_CorridaCajas',NULL,NULL),
  (N'funcion',N'dbo',N'fn_vx_conexion_en_equipo_v2',N'red',N'conexion_en_instante_de_equipo'),
  (N'funcion',N'dbo',N'fn_vx_conexion_en_v2',N'red',N'conexion_en_instante'),
  (N'funcion',N'dbo',N'fn_vx_corrida_cajas_v2',N'produccion',N'calcular_corrida_por_caja'),
  (N'funcion',N'dbo',N'fn_vx_corrida_ceros_v2',N'produccion',N'calcular_corrida_por_cero'),
  (N'funcion',N'dbo',N'fn_vx_corte_lineas_v2',N'produccion',N'corte_lineas'),
  (N'funcion',N'dbo',N'fn_vx_detalle_filas_mes_v2',N'retencion',N'detalle_filas_mes'),
  (N'funcion',N'dbo',N'fn_vx_energia_linea_v2',N'energia',N'energia_equipos_sistema'),
  (N'funcion',N'dbo',N'fn_vx_estados_parametros_v2',N'planta',N'huella_parametros_estados'),
  (N'funcion',N'dbo',N'fn_vx_lecturas_equipo_conexion_v2',N'red',N'lecturas_equipo_conexion'),
  (N'funcion',N'dbo',N'fn_vx_lecturas_equipo_v2',N'red',N'lecturas_equipo'),
  (N'funcion',N'dbo',N'fn_vx_linea_id_v2',N'planta',N'linea_por_codigo'),
  (N'funcion',N'dbo',N'fn_vx_lote_condicion_v2',N'produccion',N'lote_condicion'),
  (N'funcion',N'dbo',N'fn_vx_lote_equipo_5min_v2',N'produccion',N'lote_equipo_5min'),
  (N'funcion',N'dbo',N'fn_vx_lote_equipo_mes_v2',N'produccion',N'lote_equipo_mes'),
  (N'funcion',N'dbo',N'fn_vx_lote_equipo_total_v2',N'produccion',N'lote_equipo_total'),
  (N'funcion',N'dbo',N'fn_vx_modo_demo_v2',N'sistema',N'modo_demo_activo'),
  (N'funcion',N'dbo',N'fn_vx_motor_vigente_v2',N'mantenimiento',N'motor_vigente'),
  (N'funcion',N'dbo',N'fn_vx_nivel_pestana_v2',N'seguridad',N'nivel_pestana'),
  (N'funcion',N'dbo',N'fn_vx_parametro_v2',N'sistema',N'valor_parametro'),
  (N'funcion',N'dbo',N'fn_vx_planta_id_v2',N'planta',N'planta_por_codigo'),
  (N'funcion',N'dbo',N'fn_vx_produccion_duracion_h_v2',N'produccion',N'duracion_estimada_horas'),
  (N'funcion',N'dbo',N'fn_vx_produccion_tramo_cajas_v2',N'produccion',N'detalle_corrida'),
  (N'funcion',N'dbo',N'fn_vx_produccion_tramo_ceros_v2',N'produccion',N'calcular_corrida_en_vivo'),
  (N'funcion',N'dbo',N'fn_vx_produccion_tramo_resumen_v2',N'produccion',N'totales_corrida'),
  (N'funcion',N'dbo',N'fn_vx_resumen_caja_calc_v2',N'planta',N'calcular_resumen_diario_caja'),
  (N'funcion',N'dbo',N'fn_vx_resumen_equipo_calc_v2',N'planta',N'calcular_resumen_diario_equipo'),
  (N'funcion',N'dbo',N'fn_vx_tomas_equipo_en_v2',N'red',N'tomas_de_equipo_en_instante'),
  (N'funcion',N'dbo',N'fn_vx_ubicacion_cero_en_v2',N'planta',N'ubicacion_cero_vigente_en'),
  (N'funcion',N'dbo',N'fn_vx_umbral_v2',N'red',N'umbral_vigente'),
  (N'procedimiento',N'dbo',N'sp_vx_actor_verificar_v2',N'seguridad',N'verificar_actor'),
  (N'procedimiento',N'dbo',N'sp_vx_arbol_obtener_v2',N'planta',N'obtener_arbol'),
  (N'procedimiento',N'dbo',N'sp_vx_archivo_mensual_listar_v2',N'retencion',N'listar_archivos_mensuales'),
  (N'procedimiento',N'dbo',N'sp_vx_archivo_mensual_registrar_v2',N'retencion',N'registrar_archivo_mensual'),
  (N'procedimiento',N'dbo',N'sp_vx_area_guardar_v2',N'planta',N'guardar_seccion'),
  (N'procedimiento',N'dbo',N'sp_vx_auditar_v2',N'seguridad',N'auditar'),
  (N'procedimiento',N'dbo',N'sp_vx_auditoria_listar_v2',N'seguridad',N'listar_auditoria'),
  (N'procedimiento',N'dbo',N'sp_vx_baliza_asignar_v2',N'red',N'asignar_baliza'),
  (N'procedimiento',N'dbo',N'sp_vx_baliza_guardar_v2',N'red',N'guardar_baliza'),
  (N'procedimiento',N'dbo',N'sp_vx_caja_activar_v2',N'red',N'activar_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_caja_desactivar_v2',N'red',N'desactivar_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_caja_detalle_obtener_v2',N'red',N'obtener_detalle_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_caja_editar_v2',N'red',N'editar_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_caja_guardar_v2',N'red',N'guardar_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_calendario_lineas_guardar_v2',N'produccion',N'guardar_calendario_lineas'),
  (N'procedimiento',N'dbo',N'sp_vx_cambio_estado_clasificar_v2',N'bandeja',N'clasificar_cambio_estado'),
  (N'procedimiento',N'dbo',N'sp_vx_cambios_estado_detectar_v2',N'bandeja',N'detectar_cambios_estado'),
  (N'procedimiento',N'dbo',N'sp_vx_cambios_estado_listar_v2',N'bandeja',N'listar_consola_bandeja'),
  (N'procedimiento',N'dbo',N'sp_vx_capacidad_linea_formato_guardar_v2',N'produccion',N'guardar_capacidad_formato'),
  (N'procedimiento',N'dbo',N'sp_vx_captura_lote_recibir_v2',N'red',N'recibir_lote_ventanas_5min'),
  (N'procedimiento',N'dbo',N'sp_vx_caso_gestionar_v2',N'bandeja',N'gestionar_caso'),
  (N'procedimiento',N'dbo',N'sp_vx_catalogo_valor_guardar_v2',N'sistema',N'guardar_catalogo_valor'),
  (N'procedimiento',N'dbo',N'sp_vx_causa_paro_guardar_v2',N'bandeja',N'guardar_causa_paro'),
  (N'procedimiento',N'dbo',N'sp_vx_cierre_mes_archivar_v2',N'retencion',N'archivar_cierre_mes'),
  (N'procedimiento',N'dbo',N'sp_vx_codigo_falla_guardar_v2',N'red',N'guardar_codigo_falla'),
  (N'procedimiento',N'dbo',N'sp_vx_compilacion_datos_v2',N'retencion',N'obtener_datos_compilacion'),
  (N'procedimiento',N'dbo',N'sp_vx_compilacion_mensual_v2',N'retencion',N'compilar_mes'),
  (N'procedimiento',N'dbo',N'sp_vx_compilaciones_listar_v2',N'retencion',N'listar_compilaciones'),
  (N'procedimiento',N'dbo',N'sp_vx_componente_guardar_v2',N'mantenimiento',N'guardar_componente'),
  (N'procedimiento',N'dbo',N'sp_vx_contador_ciclo_inicial_v2',N'mantenimiento',N'abrir_ciclo_inicial'),
  (N'procedimiento',N'dbo',N'sp_vx_copia_archivo_registrar_v2',N'retencion',N'registrar_copia_archivo'),
  (N'procedimiento',N'dbo',N'sp_vx_costo_unitario_guardar_v2',N'energia',N'guardar_costo_unitario'),
  (N'procedimiento',N'dbo',N'sp_vx_costos_listar_v2',N'energia',N'listar_costos'),
  (N'procedimiento',N'dbo',N'sp_vx_dispositivo_credencial_v2',N'red',N'obtener_credencial_dispositivo'),
  (N'procedimiento',N'dbo',N'sp_vx_distribucion_obtener_v2',N'red',N'obtener_distribucion_cajas'),
  (N'procedimiento',N'dbo',N'sp_vx_equipo_guardar_v2',N'planta',N'guardar_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_equipo_mover_v2',N'planta',N'mover_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_equipo_rol_cambiar_v2',N'planta',N'cambiar_rol_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_equipos_listar_v2',N'planta',N'listar_ceros'),
  (N'procedimiento',N'dbo',N'sp_vx_espacio_obtener_v2',N'retencion',N'obtener_espacio_disco'),
  (N'procedimiento',N'dbo',N'sp_vx_estados_recalcular_v2',N'planta',N'recalcular_estados_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_evento_inversor_clasificar_v2',N'bandeja',N'clasificar_evento_inversor'),
  (N'procedimiento',N'dbo',N'sp_vx_formato_guardar_v2',N'produccion',N'guardar_formato'),
  (N'procedimiento',N'dbo',N'sp_vx_funcion_motor_guardar_v2',N'mantenimiento',N'guardar_funcion_motor'),
  (N'procedimiento',N'dbo',N'sp_vx_get_ciclos_motor_v2',N'mantenimiento',N'obtener_ciclos_motor'),
  (N'procedimiento',N'dbo',N'sp_vx_get_estado_datos_v2',N'planta',N'obtener_actualidad_datos'),
  (N'procedimiento',N'dbo',N'sp_vx_get_horas_motor_v2',N'mantenimiento',N'obtener_horas_motor'),
  (N'procedimiento',N'dbo',N'sp_vx_get_indicadores_motor_v2',N'mantenimiento',N'obtener_indicadores_motor'),
  (N'procedimiento',N'dbo',N'sp_vx_get_intervenciones_v2',N'mantenimiento',N'obtener_intervenciones'),
  (N'procedimiento',N'dbo',N'sp_vx_get_serie_variable_v2',N'graficas',N'obtener_serie_variable'),
  (N'procedimiento',N'dbo',N'sp_vx_grafica_borrar_v2',N'graficas',N'borrar_vista_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_grafica_guardar_v2',N'graficas',N'guardar_grafica_mensual'),
  (N'procedimiento',N'dbo',N'sp_vx_grafica_obtener_v2',N'graficas',N'obtener_grafica_mensual'),
  (N'procedimiento',N'dbo',N'sp_vx_grafica_vista_guardar_v2',N'graficas',N'guardar_vista_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_graficas_bandas_v2',N'graficas',N'obtener_bandas_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_graficas_listar_v2',N'graficas',N'listar_vistas_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_graficas_objetos_v2',N'graficas',N'listar_objetos_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_graficas_series_v2',N'graficas',N'obtener_series_grafica'),
  (N'procedimiento',N'dbo',N'sp_vx_guardado_aplicar_v2',N'retencion',N'aplicar_guardado'),
  (N'procedimiento',N'dbo',N'sp_vx_huerfanas_reatribuir_v2',N'bandeja',N'reatribuir_lecturas_huerfanas'),
  (N'procedimiento',N'dbo',N'sp_vx_interrupcion_resolver_v2',N'bandeja',N'resolver_interrupcion'),
  (N'procedimiento',N'dbo',N'sp_vx_interrupciones_revisar_v2',N'red',N'detectar_interrupciones'),
  (N'procedimiento',N'dbo',N'sp_vx_intervencion_cerrar_v2',N'mantenimiento',N'cambiar_estado_intervencion'),
  (N'procedimiento',N'dbo',N'sp_vx_intervencion_personal_guardar_v2',N'mantenimiento',N'guardar_personal_intervencion'),
  (N'procedimiento',N'dbo',N'sp_vx_intervencion_repuestos_guardar_v2',N'mantenimiento',N'guardar_repuestos_intervencion'),
  (N'procedimiento',N'dbo',N'sp_vx_inversor_asignar_toma_v2',N'red',N'asignar_inversor_toma'),
  (N'procedimiento',N'dbo',N'sp_vx_inversor_registrar_v2',N'red',N'registrar_inversor'),
  (N'procedimiento',N'dbo',N'sp_vx_linea_guardar_v2',N'planta',N'guardar_linea'),
  (N'procedimiento',N'dbo',N'sp_vx_login_obtener_usuario_v2',N'seguridad',N'obtener_usuario_para_login'),
  (N'procedimiento',N'dbo',N'sp_vx_login_registrar_resultado_v2',N'seguridad',N'registrar_resultado_login'),
  (N'procedimiento',N'dbo',N'sp_vx_lote_siguiente_elegir_v2',N'produccion',N'elegir_lote_siguiente'),
  (N'procedimiento',N'dbo',N'sp_vx_lotes_vencer_v2',N'produccion',N'vencer_lotes'),
  (N'procedimiento',N'dbo',N'sp_vx_lugar_guardar_v2',N'planta',N'guardar_ubicacion'),
  (N'procedimiento',N'dbo',N'sp_vx_mapa_registros_guardar_v2',N'red',N'guardar_mapa_registros'),
  (N'procedimiento',N'dbo',N'sp_vx_medidor_guardar_v2',NULL,NULL),
  (N'procedimiento',N'dbo',N'sp_vx_medidor_lectura_registrar_v2',N'energia',N'registrar_lectura_medidor'),
  (N'procedimiento',N'dbo',N'sp_vx_modelo_inversor_guardar_v2',N'red',N'guardar_modelo_inversor'),
  (N'procedimiento',N'dbo',N'sp_vx_motor_guardar_v2',N'mantenimiento',N'guardar_motor'),
  (N'procedimiento',N'dbo',N'sp_vx_nodo_asignar_caja_v2',N'red',N'asignar_nodo_caja'),
  (N'procedimiento',N'dbo',N'sp_vx_nodo_historial_v2',N'red',N'nodo_historial'),
  (N'procedimiento',N'dbo',N'sp_vx_nodo_registrar_editar_v2',N'red',N'editar_nodo'),
  (N'procedimiento',N'dbo',N'sp_vx_nodo_retirar_caja_v2',NULL,NULL),
  (N'procedimiento',N'dbo',N'sp_vx_nodos_listar_v2',N'red',N'listar_nodos'),
  (N'procedimiento',N'dbo',N'sp_vx_opcion_captura_cambiar_v2',N'red',N'cambiar_opcion_captura'),
  (N'procedimiento',N'dbo',N'sp_vx_opcion_captura_leer_v2',N'red',N'leer_opcion_captura'),
  (N'procedimiento',N'dbo',N'sp_vx_orden_clasificar_v2',N'mantenimiento',N'clasificar_orden'),
  (N'procedimiento',N'dbo',N'sp_vx_ordenes_cargar_v2',N'mantenimiento',N'cargar_ordenes_sap'),
  (N'procedimiento',N'dbo',N'sp_vx_ordenes_confirmar_v2',N'mantenimiento',N'confirmar_carga_ordenes'),
  (N'procedimiento',N'dbo',N'sp_vx_ordenes_pendientes_v2',N'mantenimiento',N'ordenes_pendientes'),
  (N'procedimiento',N'dbo',N'sp_vx_parametro_guardar_v2',N'sistema',N'guardar_parametro'),
  (N'procedimiento',N'dbo',N'sp_vx_parametro_leer_v2',N'sistema',N'leer_parametro'),
  (N'procedimiento',N'dbo',N'sp_vx_paro_clasificar_v2',N'bandeja',N'clasificar_paro'),
  (N'procedimiento',N'dbo',N'sp_vx_paro_registrar_v2',N'bandeja',N'registrar_paro'),
  (N'procedimiento',N'dbo',N'sp_vx_paros_revisar_v2',N'bandeja',N'detectar_paros_y_advertencias'),
  (N'procedimiento',N'dbo',N'sp_vx_password_cambiar_v2',N'seguridad',N'cambiar_contrasena'),
  (N'procedimiento',N'dbo',N'sp_vx_password_restablecer_admin_v2',N'seguridad',N'restablecer_contrasena_por_admin'),
  (N'procedimiento',N'dbo',N'sp_vx_perfil_equipo_guardar_v2',N'planta',N'guardar_perfil_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_permiso_guardar_v2',N'seguridad',N'guardar_permiso'),
  (N'procedimiento',N'dbo',N'sp_vx_permiso_seccion_verificar_v2',N'seguridad',N'listar_secciones_permitidas'),
  (N'procedimiento',N'dbo',N'sp_vx_permisos_pestana_guardar_v2',N'seguridad',N'guardar_permisos_pestana'),
  (N'procedimiento',N'dbo',N'sp_vx_permisos_pestana_listar_v2',N'seguridad',N'listar_permisos_pestana'),
  (N'procedimiento',N'dbo',N'sp_vx_permisos_rol_guardar_v2',N'seguridad',N'guardar_permisos_rol'),
  (N'procedimiento',N'dbo',N'sp_vx_personal_guardar_v2',N'mantenimiento',N'guardar_tecnico'),
  (N'procedimiento',N'dbo',N'sp_vx_plan_mantenimiento_guardar_v2',N'mantenimiento',N'guardar_plan_mantenimiento'),
  (N'procedimiento',N'dbo',N'sp_vx_planta_guardar_v2',N'planta',N'guardar_planta'),
  (N'procedimiento',N'dbo',N'sp_vx_postura_registrar_v2',N'red',N'registrar_postura'),
  (N'procedimiento',N'dbo',N'sp_vx_precio_producto_guardar_v2',N'produccion',N'guardar_precio_producto'),
  (N'procedimiento',N'dbo',N'sp_vx_precio_repuesto_guardar_v2',N'mantenimiento',N'guardar_precio_repuesto'),
  (N'procedimiento',N'dbo',N'sp_vx_precios_producto_sembrar_v2',N'produccion',N'sembrar_precios_producto'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_config_cambiar_v2',N'produccion',N'cambiar_umbrales_programa'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_config_leer_v2',N'produccion',N'leer_umbrales_programa'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_corte_mes_v2',N'produccion',N'corte_mes'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_horas_confirmar_v2',N'produccion',N'confirmar_horas_corridas'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_lote_accion_v2',N'produccion',N'cambiar_estado_lote'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_lote_cerrar_v2',N'produccion',N'cerrar_lote'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_lote_detalle_v2',N'produccion',N'obtener_detalle_lote'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_lotes_listar_v2',N'produccion',N'listar_lotes'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_m2_guardar_v2',N'produccion',N'guardar_m2_corrida'),
  (N'procedimiento',N'dbo',N'sp_vx_produccion_programa_cargar_v2',N'produccion',N'cargar_programa'),
  (N'procedimiento',N'dbo',N'sp_vx_producto_guardar_v2',N'produccion',N'guardar_producto'),
  (N'procedimiento',N'dbo',N'sp_vx_programa_modificar_v2',N'produccion',N'modificar_programa'),
  (N'procedimiento',N'dbo',N'sp_vx_punto_acceso_guardar_v2',N'red',N'guardar_punto_acceso'),
  (N'procedimiento',N'dbo',N'sp_vx_purga_ejecutar_v2',N'retencion',N'ejecutar_purga'),
  (N'procedimiento',N'dbo',N'sp_vx_registrar_intervencion_v2',N'mantenimiento',N'registrar_intervencion'),
  (N'procedimiento',N'dbo',N'sp_vx_repuesto_guardar_v2',N'mantenimiento',N'guardar_repuesto'),
  (N'procedimiento',N'dbo',N'sp_vx_restablecer_demo_v2',N'sistema',N'restablecer_demo'),
  (N'procedimiento',N'dbo',N'sp_vx_restauracion_comparar_v2',N'retencion',N'comparar_restauracion'),
  (N'procedimiento',N'dbo',N'sp_vx_resumen_diario_control_v2',N'planta',N'controlar_resumen_diario'),
  (N'procedimiento',N'dbo',N'sp_vx_resumen_diario_recalcular_v2',N'planta',N'recalcular_resumen_diario'),
  (N'procedimiento',N'dbo',N'sp_vx_resumen_estados_cache_v2',N'planta',N'resumen_estados_desde_cache'),
  (N'procedimiento',N'dbo',N'sp_vx_resumen_estados_sin_lecturas_v2',N'planta',N'resumen_estados_sin_lecturas'),
  (N'procedimiento',N'dbo',N'sp_vx_resumen_estados_v2',N'planta',N'resumen_estados'),
  (N'procedimiento',N'dbo',N'sp_vx_retencion_umbral_guardar_v2',N'retencion',N'guardar_umbral_purga'),
  (N'procedimiento',N'dbo',N'sp_vx_revision_confirmar_v2',N'mantenimiento',N'confirmar_revision'),
  (N'procedimiento',N'dbo',N'sp_vx_rol_guardar_v2',N'seguridad',N'guardar_rol'),
  (N'procedimiento',N'dbo',N'sp_vx_sesion_resolver_v2',N'bandeja',N'resolver_sesion'),
  (N'procedimiento',N'dbo',N'sp_vx_sesiones_revisar_v2',N'bandeja',N'actualizar_sesiones_marcha'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_asignar_v2',N'red',N'asignar_sonda'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_baja_v2',N'red',N'dar_de_baja_sonda'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_desasignar_v2',N'red',N'desasignar_sonda'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_editar_v2',N'red',N'editar_sonda'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_historial_v2',N'red',N'sonda_historial'),
  (N'procedimiento',N'dbo',N'sp_vx_sonda_registrar_v2',N'red',N'registrar_sonda'),
  (N'procedimiento',N'dbo',N'sp_vx_sondas_listar_v2',N'red',N'listar_sondas'),
  (N'procedimiento',N'dbo',N'sp_vx_tarifa_energia_guardar_v2',N'energia',N'guardar_tarifa_energia'),
  (N'procedimiento',N'dbo',N'sp_vx_tendencia_variable_v2',N'graficas',N'obtener_tendencia_variable'),
  (N'procedimiento',N'dbo',N'sp_vx_tipo_componente_guardar_v2',N'mantenimiento',N'guardar_tipo_componente'),
  (N'procedimiento',N'dbo',N'sp_vx_tipo_equipo_guardar_v2',N'planta',N'guardar_tipo_equipo'),
  (N'procedimiento',N'dbo',N'sp_vx_toma_configurar_v2',N'red',N'configurar_toma'),
  (N'procedimiento',N'dbo',N'sp_vx_tramo_guardar_v2',N'planta',N'guardar_tramo'),
  (N'procedimiento',N'dbo',N'sp_vx_umbral_inversor_guardar_v2',N'red',N'guardar_umbral_inversor'),
  (N'procedimiento',N'dbo',N'sp_vx_usuario_area_asignar_v2',N'seguridad',N'asignar_usuario_seccion'),
  (N'procedimiento',N'dbo',N'sp_vx_usuario_crear_v2',N'seguridad',N'crear_usuario'),
  (N'procedimiento',N'dbo',N'sp_vx_usuario_guardar_v2',N'seguridad',N'guardar_usuario'),
  (N'vista',N'dbo',N'vw_AlarmaLecturasSinIdentificar_v2',N'bandeja',N'AlarmaLecturasSinIdentificar'),
  (N'vista',N'dbo',N'vw_Bandeja_v2',N'bandeja',N'Bandeja'),
  (N'vista',N'dbo',N'vw_CicloEquipo_v2',N'mantenimiento',N'CicloEquipo'),
  (N'vista',N'dbo',N'vw_CostoOportunidad_v2',N'energia',N'CostoOportunidad'),
  (N'vista',N'dbo',N'vw_EnergiaProductoLinea_v2',N'energia',N'EnergiaProductoLinea'),
  (N'vista',N'dbo',N'vw_EquipoLugarVigente_v2',N'planta',N'EquipoUbicacionVigente'),
  (N'vista',N'dbo',N'vw_EstadoMotores_v2',N'mantenimiento',N'EstadoMotores'),
  (N'vista',N'dbo',N'vw_LecturasInversor_v2',N'red',N'LecturasInversor'),
  (N'vista',N'dbo',N'vw_LotesFranjaRoja_v2',N'bandeja',N'LotesFranjaRoja'),
  (N'vista',N'dbo',N'vw_MedicionesUnificadas_v2',N'red',N'MedicionesPorVariable'),
  (N'vista',N'dbo',N'vw_NodoEquiposVigente_v2',N'red',N'NodoEquiposVigente'),
  (N'vista',N'dbo',N'vw_ResumenIntervenciones_v2',N'mantenimiento',N'ResumenIntervenciones'),
  (N'vista',N'dbo',N'vw_ResumenMensualCaja_v2',N'planta',N'ResumenMensualCaja'),
  (N'vista',N'dbo',N'vw_ResumenMensualEquipo_v2',N'planta',N'ResumenMensualEquipo'),
  (N'vista',N'dbo',N'vw_ResumenMensualLinea_v2',N'planta',N'ResumenMensualLinea'),
  (N'vista',N'dbo',N'vw_SerieCorriente_v2',N'graficas',N'SerieCorriente'),
  (N'vista',N'dbo',N'vw_UbicacionCeroVigente_v2',N'planta',N'UbicacionCeroVigente'),
  (N'tabla',N'v2',N'ArchivosDetalle',N'retencion',N'ArchivosMensuales'),
  (N'tabla',N'v2',N'AsignacionesEquipo',N'planta',N'AsignacionesEquipo'),
  (N'tabla',N'v2',N'Auditoria',N'seguridad',N'Auditoria'),
  (N'tabla',N'v2',N'Balizas',N'red',N'Balizas'),
  (N'tabla',N'v2',N'BloquesEstado',N'planta',N'BloquesEstado'),
  (N'tabla',N'v2',N'Cajas',N'red',N'Cajas'),
  (N'tabla',N'v2',N'CalendarioSistemas',N'produccion',N'CalendarioSistemas'),
  (N'tabla',N'v2',N'CambiosEstado',N'bandeja',N'AvisosBandeja'),
  (N'tabla',N'v2',N'CapacidadFormato',N'produccion',N'CapacidadFormato'),
  (N'tabla',N'v2',N'CargasOrdenesMant',N'mantenimiento',N'CargasOrdenesMantenimiento'),
  (N'tabla',N'v2',N'CasosGestion',N'bandeja',N'CasosGestion'),
  (N'tabla',N'v2',N'Catalogos',N'sistema',N'Catalogos'),
  (N'tabla',N'v2',N'CausasParo',N'bandeja',N'CausasParo'),
  (N'tabla',N'v2',N'CiclosMotor',N'mantenimiento',N'CiclosMotor'),
  (N'tabla',N'v2',N'CodigosFalla',N'red',N'CodigosFallaInversor'),
  (N'tabla',N'v2',N'Componentes',N'mantenimiento',N'Componentes'),
  (N'tabla',N'v2',N'CorridasLote',N'produccion',N'CorridasLote'),
  (N'tabla',N'v2',N'CostosUnitarios',N'energia',N'CostosUnitarios'),
  (N'tabla',N'v2',N'Equipos',N'planta',N'Equipos'),
  (N'tabla',N'v2',N'Eventos',N'bandeja',N'EventosInversor'),
  (N'tabla',N'v2',N'EventosRed',N'red',N'EventosRed'),
  (N'tabla',N'v2',N'FuncionesMotor',N'mantenimiento',N'FuncionesMotor'),
  (N'tabla',N'v2',N'GraficasGuardadas',N'graficas',N'GraficasGuardadas'),
  (N'tabla',N'v2',N'HistorialPlanes',N'produccion',N'HistorialPlanes'),
  (N'tabla',N'v2',N'IntervencionPersonal',N'mantenimiento',N'PersonalIntervencion'),
  (N'tabla',N'v2',N'IntervencionRepuestos',N'mantenimiento',N'RepuestosIntervencion'),
  (N'tabla',N'v2',N'Intervenciones',N'mantenimiento',N'Intervenciones'),
  (N'tabla',N'v2',N'Inversores',N'red',N'Inversores'),
  (N'tabla',N'v2',N'LecturasInversor5min',N'red',N'LecturasInversor5Min'),
  (N'tabla',N'v2',N'LecturasMedidorEnergia',N'energia',N'LecturasMedidorEnergia'),
  (N'tabla',N'v2',N'LecturasNodo5min',N'red',N'LecturasNodo5Min'),
  (N'tabla',N'v2',N'MapaLlaves',N'sistema',N'EquivalenciasLlaves'),
  (N'tabla',N'v2',N'MapaRegistrosInversor',N'red',N'MapaRegistrosInversor'),
  (N'tabla',N'v2',N'ModelosInversor',N'red',N'ModelosInversor'),
  (N'tabla',N'v2',N'Motores',N'mantenimiento',N'Motores'),
  (N'tabla',N'v2',N'MovimientosEquipo',N'planta',N'MovimientosEquipo'),
  (N'tabla',N'v2',N'Paquetes',N'red',N'PaquetesRecibidos'),
  (N'tabla',N'v2',N'Parametros',N'sistema',N'Parametros'),
  (N'tabla',N'v2',N'Paros',N'bandeja',N'Paros'),
  (N'tabla',N'v2',N'Permisos',N'seguridad',N'Permisos'),
  (N'tabla',N'v2',N'PlanesMantenimiento',N'mantenimiento',N'PlanesMantenimiento'),
  (N'tabla',N'v2',N'Plantas',N'planta',N'Plantas'),
  (N'tabla',N'v2',N'PreciosProducto',N'produccion',N'PreciosProducto'),
  (N'tabla',N'v2',N'PreciosRepuesto',N'mantenimiento',N'PreciosRepuesto'),
  (N'tabla',N'v2',N'ProduccionFormatos',N'produccion',N'Formatos'),
  (N'tabla',N'v2',N'ProduccionLoteCierre',N'produccion',N'CierresLote'),
  (N'tabla',N'v2',N'ProduccionLoteEquipo',N'produccion',N'LoteEquipoMes'),
  (N'tabla',N'v2',N'ProduccionLotes',N'produccion',N'Lotes'),
  (N'tabla',N'v2',N'ProduccionProductos',N'produccion',N'Productos'),
  (N'tabla',N'v2',N'ProgramasMensuales',N'produccion',N'ProgramasMensuales'),
  (N'tabla',N'v2',N'PuntosAcceso',N'red',N'PuntosAcceso'),
  (N'tabla',N'v2',N'Repuestos',N'mantenimiento',N'Repuestos'),
  (N'tabla',N'v2',N'ResumenDiarioCaja',N'planta',N'ResumenDiarioCaja'),
  (N'tabla',N'v2',N'ResumenDiarioEquipo',N'planta',N'ResumenDiarioEquipo'),
  (N'tabla',N'v2',N'Roles',N'seguridad',N'Roles'),
  (N'tabla',N'v2',N'Secciones',N'planta',N'Secciones'),
  (N'tabla',N'v2',N'SesionesMarcha',N'bandeja',N'SesionesMarcha'),
  (N'tabla',N'v2',N'Sistemas',N'planta',N'Sistemas'),
  (N'tabla',N'v2',N'Sondas',N'red',N'Sondas'),
  (N'tabla',N'v2',N'TareasProgramadas',N'sistema',N'TareasProgramadas'),
  (N'tabla',N'v2',N'TiposEquipo',N'planta',N'TiposEquipo'),
  (N'tabla',N'v2',N'Tramos',N'planta',N'Tramos'),
  (N'tabla',N'v2',N'Ubicaciones',N'planta',N'Ubicaciones'),
  (N'tabla',N'v2',N'Umbrales',N'red',N'Umbrales'),
  (N'tabla',N'v2',N'UsuarioRoles',N'seguridad',N'UsuarioRoles'),
  (N'tabla',N'v2',N'Usuarios',N'seguridad',N'Usuarios'),
  (N'tabla',N'v2',N'Variables',N'red',N'Variables'),
  (N'tabla',N'v2',N'schema_migrations',N'sistema',N'MigracionesAplicadas'),
  (N'secuencia',N'v2',N'ProduccionLoteConsecutivo',N'produccion',N'ConsecutivoLote');

-- ---------- 1. Guardas ----------
IF (SELECT COUNT(*) FROM #map) <> 277 THROW 50890, N'V089: la tabla de equivalencias no trae las 277 filas esperadas.', 1;
DECLARE @msg NVARCHAR(2000);
SELECT @msg = STRING_AGG(m.clave_vieja, N', ') FROM #map m
 WHERE m.tipo IN (N'tabla', N'secuencia') AND OBJECT_ID(m.clave_q) IS NULL AND OBJECT_ID(QUOTENAME(m.esq_nuevo) + N'.' + QUOTENAME(m.nom_nuevo)) IS NULL;
IF @msg IS NOT NULL BEGIN SET @msg = N'V089: faltan estas tablas/SEQUENCE (ni con nombre viejo ni nuevo): ' + @msg; THROW 50891, @msg, 1; END;
SET @msg = NULL;
SELECT @msg = STRING_AGG(m.clave_vieja, N', ') FROM #map m
  JOIN sys.objects o ON o.object_id = OBJECT_ID(m.clave_q) JOIN sys.sql_modules sm ON sm.object_id = o.object_id
 WHERE m.tipo IN (N'vista', N'funcion', N'procedimiento') AND sm.is_schema_bound = 1;
IF @msg IS NOT NULL BEGIN SET @msg = N'V089: objetos con SCHEMABINDING, hay que ordenar su borrado a mano: ' + @msg; THROW 50892, @msg, 1; END;
SET @msg = NULL;
SELECT @msg = STRING_AGG(ro.name, N', ') FROM sys.sql_expression_dependencies d
  JOIN #map m ON m.esq_viejo = ISNULL(d.referenced_schema_name, N'dbo') AND m.nom_viejo = d.referenced_entity_name
  JOIN sys.objects ro ON ro.object_id = d.referencing_id
 WHERE m.tipo IN (N'vista', N'funcion', N'procedimiento') AND ro.type IN ('U', 'D', 'C');
IF @msg IS NOT NULL BEGIN SET @msg = N'V089: DEFAULT/CHECK/columna calculada que depende de un objeto dbo que se borra: ' + @msg; THROW 50893, @msg, 1; END;
IF EXISTS (SELECT 1 FROM sys.types WHERE schema_id = SCHEMA_ID(N'v2') AND is_user_defined = 1)
    THROW 50894, N'V089: v2 tiene tipos de usuario; decidir su esquema antes de mover.', 1;

-- ---------- 2. Esquemas ----------
DECLARE @e SYSNAME, @sql NVARCHAR(MAX);
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR SELECT n FROM (VALUES (N'planta'),(N'red'),(N'produccion'),(N'mantenimiento'),(N'energia'),(N'bandeja'),(N'graficas'),(N'retencion'),(N'seguridad'),(N'sistema')) x(n);
OPEN ce; FETCH NEXT FROM ce INTO @e;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF SCHEMA_ID(@e) IS NULL EXEC (N'CREATE SCHEMA ' + @e + N' AUTHORIZATION dbo');
    FETCH NEXT FROM ce INTO @e;
END;
CLOSE ce; DEALLOCATE ce;

-- ---------- 3. Captura de permisos y disparadores ----------
-- 3a. permisos por objeto de tablas y SEQUENCE (se pierden al cambiar de esquema)
SELECT USER_NAME(dp.grantee_principal_id) AS grantee, dp.permission_name, dp.state_desc, m.esq_nuevo, m.nom_nuevo,
       CASE WHEN dp.minor_id > 0 THEN COL_NAME(dp.major_id, dp.minor_id) END AS col
  INTO #pobj
  FROM sys.database_permissions dp JOIN sys.objects o ON o.object_id = dp.major_id
  JOIN #map m ON m.esq_viejo = SCHEMA_NAME(o.schema_id) AND m.nom_viejo = o.name
 WHERE dp.class = 1 AND m.tipo IN (N'tabla', N'secuencia') AND dp.grantee_principal_id NOT IN (0, 1, 2);
-- 3b. permisos a nivel de esquema (v2 y dbo) y de objetos dbo que se borran -> a cada esquema nuevo
CREATE TABLE #pesq (grantee SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, permission_name NVARCHAR(128) COLLATE DATABASE_DEFAULT NOT NULL, state_desc NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, esq SYSNAME COLLATE DATABASE_DEFAULT NOT NULL);
INSERT INTO #pesq
SELECT DISTINCT USER_NAME(dp.grantee_principal_id), dp.permission_name, dp.state_desc, e.n
  FROM sys.database_permissions dp CROSS JOIN (VALUES (N'planta'),(N'red'),(N'produccion'),(N'mantenimiento'),(N'energia'),(N'bandeja'),(N'graficas'),(N'retencion'),(N'seguridad'),(N'sistema')) e(n)
 WHERE dp.class = 3 AND dp.major_id IN (SCHEMA_ID(N'v2'), SCHEMA_ID(N'dbo')) AND dp.grantee_principal_id NOT IN (0, 1, 2);
INSERT INTO #pesq
SELECT DISTINCT USER_NAME(dp.grantee_principal_id), dp.permission_name, dp.state_desc, m.esq_nuevo
  FROM sys.database_permissions dp JOIN sys.objects o ON o.object_id = dp.major_id
  JOIN #map m ON m.esq_viejo = SCHEMA_NAME(o.schema_id) AND m.nom_viejo = o.name
 WHERE dp.class = 1 AND m.tipo IN (N'vista', N'funcion', N'procedimiento') AND m.esq_nuevo IS NOT NULL
   AND dp.grantee_principal_id NOT IN (0, 1, 2) AND USER_NAME(dp.grantee_principal_id) <> N'vertex_retencion'
   AND dp.state_desc IN (N'GRANT', N'GRANT_WITH_GRANT_OPTION', N'DENY');
-- 3c. disparadores de v2
CREATE TABLE #trg (id INT IDENTITY(1, 1) PRIMARY KEY, esq_viejo SYSNAME COLLATE DATABASE_DEFAULT, nom_viejo SYSNAME COLLATE DATABASE_DEFAULT, esq_nuevo SYSNAME COLLATE DATABASE_DEFAULT, def NVARCHAR(MAX) COLLATE DATABASE_DEFAULT);
INSERT INTO #trg (esq_viejo, nom_viejo, esq_nuevo, def)
SELECT SCHEMA_NAME(t.schema_id), tr.name, m.esq_nuevo, OBJECT_DEFINITION(tr.object_id)
  FROM sys.triggers tr JOIN sys.objects t ON t.object_id = tr.parent_id
  JOIN #map m ON m.esq_viejo = SCHEMA_NAME(t.schema_id) AND m.nom_viejo = t.name AND m.tipo = N'tabla'
 WHERE tr.parent_class = 1;
IF EXISTS (SELECT 1 FROM #trg WHERE def IS NULL) THROW 50895, N'V089: un disparador de v2 no deja leer su definicion (cifrado o sin permiso).', 1;

-- ---------- 4. DROP de vistas, funciones y procedimientos viejos ----------
SET @sql = N'';
SELECT @sql += N'DROP VIEW ' + m.clave_q + N';' + CHAR(10) FROM #map m JOIN sys.objects o ON o.object_id = OBJECT_ID(m.clave_q) AND o.type = 'V' WHERE m.tipo = N'vista';
SELECT @sql += N'DROP FUNCTION ' + m.clave_q + N';' + CHAR(10) FROM #map m JOIN sys.objects o ON o.object_id = OBJECT_ID(m.clave_q) AND o.type IN ('FN', 'IF', 'TF') WHERE m.tipo = N'funcion';
SELECT @sql += N'DROP PROCEDURE ' + m.clave_q + N';' + CHAR(10) FROM #map m JOIN sys.objects o ON o.object_id = OBJECT_ID(m.clave_q) AND o.type = 'P' WHERE m.tipo = N'procedimiento';
IF LEN(@sql) > 0 EXEC (@sql);

-- ---------- 5. Disparadores fuera; tablas y SEQUENCE a su esquema nuevo ----------
SET @sql = N'';
SELECT @sql += N'DROP TRIGGER ' + QUOTENAME(esq_viejo) + N'.' + QUOTENAME(nom_viejo) + N';' + CHAR(10) FROM #trg;
IF LEN(@sql) > 0 EXEC (@sql);

DECLARE @tipo NVARCHAR(20), @ev SYSNAME, @nv SYSNAME, @en SYSNAME, @nn SYSNAME, @tc CHAR(2);
DECLARE ct CURSOR LOCAL FAST_FORWARD FOR SELECT tipo, esq_viejo, nom_viejo, esq_nuevo, nom_nuevo FROM #map WHERE tipo IN (N'tabla', N'secuencia') ORDER BY nom_viejo;
OPEN ct; FETCH NEXT FROM ct INTO @tipo, @ev, @nv, @en, @nn;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @tc = CASE WHEN @tipo = N'tabla' THEN 'U' ELSE 'SO' END;
    IF OBJECT_ID(QUOTENAME(@ev) + N'.' + QUOTENAME(@nv), @tc) IS NOT NULL
    BEGIN
        SET @sql = N'ALTER SCHEMA ' + QUOTENAME(@en) + N' TRANSFER OBJECT::' + QUOTENAME(@ev) + N'.' + QUOTENAME(@nv);
        EXEC (@sql);
    END
    IF @nv <> @nn AND OBJECT_ID(QUOTENAME(@en) + N'.' + QUOTENAME(@nv), @tc) IS NOT NULL AND OBJECT_ID(QUOTENAME(@en) + N'.' + QUOTENAME(@nn), @tc) IS NULL
    BEGIN
        SET @sql = QUOTENAME(@en) + N'.' + QUOTENAME(@nv);
        EXEC sp_rename @objname = @sql, @newname = @nn, @objtype = N'OBJECT';
    END;
    FETCH NEXT FROM ct INTO @tipo, @ev, @nv, @en, @nn;
END;
CLOSE ct; DEALLOCATE ct;

-- ---------- 6. Funcion del interruptor y disparadores recreados ----------
EXEC (N'CREATE OR ALTER FUNCTION sistema.modo_demo_activo ()
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM sistema.Parametros
                             WHERE clave = ''MODO_DEMO_SIN_SELLO'' AND ambito = ''GLOBAL'' AND ambito_id IS NULL
                               AND vigente_hasta IS NULL AND valor = N''1'')
                THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END;
END;');

DECLARE @i INT = 1, @n INT = (SELECT COUNT(*) FROM #trg), @def NVARCHAR(MAX), @ns SYSNAME, @v NVARCHAR(400), @nw NVARCHAR(400);
WHILE @i <= @n
BEGIN
    SELECT @def = def, @ns = esq_nuevo FROM #trg WHERE id = @i;
    DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT clave_vieja, esq_nuevo + N'.' + nom_nuevo FROM #map WHERE nom_nuevo IS NOT NULL ORDER BY LEN(clave_vieja) DESC;
    OPEN cm; FETCH NEXT FROM cm INTO @v, @nw;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @def = REPLACE(@def, @v, @nw);
        FETCH NEXT FROM cm INTO @v, @nw;
    END;
    CLOSE cm; DEALLOCATE cm;
    SET @def = REPLACE(@def, N'v2.TR_v2_', @ns + N'.TR_');
    SET @def = REPLACE(@def, N'TR_v2_', N'TR_');
    EXEC (@def);
    SET @i += 1;
END;

-- ---------- 7. Permisos ----------
DECLARE @g SYSNAME, @p NVARCHAR(128), @st NVARCHAR(60), @es SYSNAME, @col SYSNAME, @on NVARCHAR(400);
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT grantee, permission_name, state_desc, esq FROM #pesq WHERE grantee IS NOT NULL;
OPEN cp; FETCH NEXT FROM cp INTO @g, @p, @st, @es;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = CASE WHEN @st = N'DENY' THEN N'DENY ' ELSE N'GRANT ' END + @p + N' ON SCHEMA::' + QUOTENAME(@es) + N' TO ' + QUOTENAME(@g)
             + CASE WHEN @st = N'GRANT_WITH_GRANT_OPTION' THEN N' WITH GRANT OPTION' ELSE N'' END;
    EXEC (@sql);
    FETCH NEXT FROM cp INTO @g, @p, @st, @es;
END;
CLOSE cp; DEALLOCATE cp;
DECLARE co CURSOR LOCAL FAST_FORWARD FOR SELECT grantee, permission_name, state_desc, esq_nuevo, nom_nuevo, col FROM #pobj WHERE grantee IS NOT NULL;
OPEN co; FETCH NEXT FROM co INTO @g, @p, @st, @en, @nn, @col;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @on = QUOTENAME(@en) + N'.' + QUOTENAME(@nn);
    SET @sql = CASE WHEN @st = N'DENY' THEN N'DENY ' ELSE N'GRANT ' END + @p
             + CASE WHEN @col IS NOT NULL THEN N' (' + QUOTENAME(@col) + N')' ELSE N'' END
             + N' ON OBJECT::' + @on + N' TO ' + QUOTENAME(@g)
             + CASE WHEN @st = N'GRANT_WITH_GRANT_OPTION' THEN N' WITH GRANT OPTION' ELSE N'' END;
    EXEC (@sql);
    FETCH NEXT FROM co INTO @g, @p, @st, @en, @nn, @col;
END;
CLOSE co; DEALLOCATE co;

-- ---------- 8. Comprobacion final (revierte todo si falla) ----------
SET @msg = NULL;
SELECT @msg = STRING_AGG(o.name, N', ') FROM sys.objects o
 WHERE o.schema_id = SCHEMA_ID(N'v2') AND o.parent_object_id = 0 AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF', 'SO');
IF @msg IS NOT NULL BEGIN SET @msg = N'V089: quedaron objetos en v2 sin equivalencia: ' + @msg; THROW 50896, @msg, 1; END;
SET @msg = NULL;
SELECT @msg = STRING_AGG(m.clave_vieja, N', ') FROM #map m WHERE m.tipo IN (N'vista', N'funcion', N'procedimiento') AND OBJECT_ID(m.clave_q) IS NOT NULL;
IF @msg IS NOT NULL BEGIN SET @msg = N'V089: quedaron objetos dbo viejos: ' + @msg; THROW 50897, @msg, 1; END;
IF (SELECT COUNT(*) FROM #map m WHERE m.tipo = N'tabla' AND OBJECT_ID(QUOTENAME(m.esq_nuevo) + N'.' + QUOTENAME(m.nom_nuevo), N'U') IS NOT NULL) <> 68
    THROW 50898, N'V089: no estan las 68 tablas con su nombre nuevo.', 1;
IF OBJECT_ID(N'produccion.ConsecutivoLote', N'SO') IS NULL THROW 50898, N'V089: falta la SEQUENCE produccion.ConsecutivoLote.', 1;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V089')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V089', N'nombres_claros (esquemas, tablas y SEQUENCE renombradas; objetos viejos borrados)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V089__nombres_claros'), 2)), 0);

COMMIT TRANSACTION;

-- Conteos por esquema (solo lectura)
SELECT s.name AS esquema,
       SUM(CASE WHEN o.type = 'U' THEN 1 ELSE 0 END) AS tablas,
       SUM(CASE WHEN o.type = 'V' THEN 1 ELSE 0 END) AS vistas,
       SUM(CASE WHEN o.type IN ('FN', 'IF', 'TF') THEN 1 ELSE 0 END) AS funciones,
       SUM(CASE WHEN o.type = 'P' THEN 1 ELSE 0 END) AS procedimientos,
       SUM(CASE WHEN o.type = 'SO' THEN 1 ELSE 0 END) AS secuencias,
       SUM(CASE WHEN o.type = 'TR' THEN 1 ELSE 0 END) AS disparadores
  FROM sys.schemas s LEFT JOIN sys.objects o ON o.schema_id = s.schema_id AND o.is_ms_shipped = 0
 WHERE s.name IN (N'v2', N'dbo', N'planta',N'red',N'produccion',N'mantenimiento',N'energia',N'bandeja',N'graficas',N'retencion',N'seguridad',N'sistema') GROUP BY s.name ORDER BY s.name;
-- Esperado tras V089 (antes de aplicar_funciones_vistas_y_procedimientos.ps1): 68 tablas + 1 SEQUENCE repartidas; v2 sin nada; vistas/funciones/procedimientos en 0.
-- Disparadores recreados:
SELECT SCHEMA_NAME(t.schema_id) AS esquema, tr.name AS disparador, OBJECT_NAME(tr.parent_id) AS tabla FROM sys.triggers tr JOIN sys.objects t ON t.object_id = tr.object_id WHERE tr.parent_class = 1 ORDER BY 1, 2;
-- Textos de disparadores que aun mencionan v2. (debe salir vacio):
SELECT OBJECT_NAME(object_id) AS objeto FROM sys.sql_modules WHERE definition LIKE N'%v2.%' AND OBJECTPROPERTY(object_id, N'IsTrigger') = 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
