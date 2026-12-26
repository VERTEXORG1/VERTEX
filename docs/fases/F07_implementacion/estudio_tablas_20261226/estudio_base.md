# Estudio VERTEX_V2 (solo lectura, 25/12/2026)
Marcas: cifras de catálogo/datos = medido; escribe/lee = leído en código (texto de sys.sql_modules, sin comentarios; 183 módulos; el backend con SQL directo no está en esas columnas).

## 68 tablas
| tabla | filas | MB (datos+índices) | escribe | lee | qué guarda | propuesta | ahorro | riesgo | cierres |
|---|---|---|---|---|---|---|---|---|---|
| bandeja.AvisosBandeja | 206 | .20+.21 NONE | TR_CambiosEstado_no_borrar, clasificar_cambio_estado, clasificar_paro +4 | AlarmaLecturasSinIdentificar, Bandeja, TR_CambiosEstado_no_borrar +10 | Avisos de cambios de estado/inversor y su clasificación | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| bandeja.CasosGestion | 4 | .07+.14 NONE | gestionar_caso | gestionar_caso | Estado de gestión de un caso (origen+clave) | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| bandeja.CausasParo | 23 | .07+.07 NONE | g_causa_paro | clasificar_cambio_estado, clasificar_paro, detectar_paros_y_advertencias +5 | Catálogo de causas de paro | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| bandeja.EventosInversor | 34338 | .88+1.27 PAGE | TR_Eventos_no_borrar, recibir_lote_ventanas_5min | TR_Eventos_no_borrar, detectar_paros_y_advertencias, gestionar_caso +3 | Eventos (falla, frecuencia, postura) por inversor | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| bandeja.Paros | 1138 | .38+.39 NONE | TR_Paros_no_borrar, clasificar_cambio_estado, clasificar_paro +4 | Bandeja, TR_Paros_no_borrar, clasificar_paro +7 | Paros propuestos y clasificados | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| bandeja.SesionesMarcha | 1393 | .38+1.71 NONE | TR_SesionesMarcha_no_borrar, actualizar_sesiones_marcha, detectar_paros_y_advertencias +2 | Bandeja, TR_SesionesMarcha_no_borrar, actualizar_sesiones_marcha +5 | Sesiones de marcha de inversor/motor | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| energia.CostosUnitarios | 3 | .07+.14 NONE | g_costo_unitario, g_tarifa_energia | g_costo_unitario, g_tarifa_energia, ob_series_grafica +1 | Costo kWh por franja y concepto | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| energia.LecturasMedidorEnergia | 105 | .07+.00 NONE | registrar_lectura_medidor | registrar_lectura_medidor | kWh de medidores por periodo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| graficas.GraficasGuardadas | 6 | .33+.07 NONE | borrar_vista_grafica, g_grafica_mensual, g_vista_grafica | g_vista_grafica, ls_vistas_grafica, ls_compilaciones | Vistas y gráficas mensuales (SVG) | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.CargasOrdenesMantenimiento | 0 | .07+.00 NONE | cargar_ordenes_sap, confirmar_carga_ordenes | cargar_ordenes_sap, confirmar_carga_ordenes | Cargas de órdenes SAP | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.CiclosMotor | 135 | .07+.28 NONE | registrar_intervencion | CicloEquipo, registrar_intervencion | Ciclos de motor/CERO | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.Componentes | 12 | .07+.00 NONE | g_componente | g_componente | Repuestos serializados | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.FuncionesMotor | 4 | .07+.07 NONE | g_funcion_motor, g_perfil_equipo | actualizar_sesiones_marcha, g_funcion_motor, g_motor +9 | Funciones de motor por tipo de equipo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.Intervenciones | 21 | .07+.21 NONE | cargar_ordenes_sap, registrar_intervencion | detectar_paros_y_advertencias, gestionar_caso, ob_series_grafica +9 | Órdenes de mantenimiento | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.Motores | 218 | .13+.07 NONE | g_motor | actualizar_sesiones_marcha, g_motor, registrar_intervencion +12 | Placa de cada motor | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.PersonalIntervencion | 39 | .07+.00 NONE | — | ob_series_grafica | Horas por técnico e intervención | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.PlanesMantenimiento | 3 | .07+.00 NONE | g_plan_mantenimiento | CicloEquipo, g_plan_mantenimiento | Planes por días/horas/variable | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.PreciosRepuesto | 1 | .07+.07 NONE | g_precio_repuesto | g_precio_repuesto | Precio vigente de repuesto | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.Repuestos | 22 | .07+.07 NONE | g_repuesto | g_componente, g_precio_repuesto, g_repuesto +2 | Catálogo de repuestos | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| mantenimiento.RepuestosIntervencion | 23 | .07+.00 NONE | g_repuestos_intervencion | g_repuestos_intervencion | Repuestos usados por intervención | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.AsignacionesEquipo | 519 | .26+.53 NONE | g_componente, g_motor, TR_AsignacionesEquipo_no_borrar +6 | actualizar_sesiones_marcha, CicloEquipo, g_componente +19 | Historia de motor/sonda/baliza/rol por equipo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.BloquesEstado | 1555102 | 33.32+1.46 PAGE | — | ob_series_grafica, calcular_resumen_diario_equipo, comparar_restauracion +2 | Estado por ventana (R) y tramos (T) | dejar (quitar R = fase aparte) | 0 (posible ~35 MB) | alto: punto 34 usa R como semilla; cuenta en cierres | R entra: archivo, conteo y purga |
| planta.Equipos | 190 | .07+.07 NONE | clasificar_cambio_estado, clasificar_paro, detectar_paros_y_advertencias +4 | Bandeja, actualizar_sesiones_marcha, clasificar_cambio_estado +50 | Equipos (CEROS y otros) | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.MovimientosEquipo | 297 | .20+.34 NONE | actualizar_sesiones_marcha, TR_MovimientosEquipo_no_borrar, mover_equipo +1 | actualizar_sesiones_marcha, CicloEquipo, EquipoUbicacionVigente +20 | Ubicación/inversor de cada equipo en el tiempo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.Plantas | 1 | .07+.07 NONE | g_planta | detectar_paros_y_advertencias, registrar_paro, g_costo_unitario +26 | Planta | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.ResumenDiarioCaja | 6517 | .82+.00 PAGE | recalcular_resumen_diario | controlar_resumen_diario, recalcular_resumen_diario, LoteMes +3 | Resumen diario por caja | dejar | 0 | quitarla frena pantallas | compilación y comparación |
| planta.ResumenDiarioEquipo | 20102 | 1.63+.00 PAGE | recalcular_resumen_diario | ResumenMensualEquipo, controlar_resumen_diario, recalcular_resumen_diario +3 | Resumen diario por equipo | dejar | 0 | quitarla frena pantallas | compilación y comparación |
| planta.Secciones | 9 | .07+.07 NONE | g_seccion | Bandeja, detectar_paros_y_advertencias, registrar_paro +22 | Secciones de planta | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.Sistemas | 6 | .07+.07 NONE | detectar_paros_y_advertencias, ob_series_grafica, g_linea | Bandeja, detectar_cambios_estado, detectar_paros_y_advertencias +43 | Líneas/sistemas | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.TiposEquipo | 3 | .07+.07 NONE | g_perfil_equipo, g_tipo_equipo | detectar_cambios_estado, EnergiaProductoLinea, energia_equipos_sistema +22 | Tipos de equipo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.Tramos | 120 | .07+.21 NONE | g_tramo | registrar_paro, CostoOportunidad, ls_objetos_grafica +10 | Tramos de línea | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| planta.Ubicaciones | 14 | .07+.07 NONE | g_ubicacion | ob_tendencia_variable, cargar_ordenes_sap, registrar_intervencion +9 | Ubicaciones y plano | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.CalendarioSistemas | 10 | .07+.07 NONE | detectar_paros_y_advertencias, TR_CalendarioSistemas_no_borrar, g_calendario_lineas | detectar_paros_y_advertencias, CostoOportunidad, TR_CalendarioSistemas_no_borrar +1 | Calendario por línea | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.CapacidadFormato | 10 | .07+.07 NONE | g_capacidad_formato | CostoOportunidad, ob_series_grafica, duracion_estimada_horas +3 | Capacidad por formato | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.CierresLote | 68 | .13+.00 NONE | TR_ProduccionLoteCierre_inmutable, cerrar_lote | EnergiaProductoLinea, TR_ProduccionLoteCierre_inmutable, TR_ProduccionLotes_plan_inmutable +4 | Cierre de lote con m2 | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.CorridasLote | 71 | .07+.28 NONE | TR_CorridasLote_no_borrar, cambiar_estado_lote, cerrar_lote +4 | CostoOportunidad, EnergiaProductoLinea, ob_series_grafica +21 | Corridas de lote selladas | dejar | 0 | sellado con hash | leída por archivar/compilar |
| produccion.Formatos | 5 | .07+.07 NONE | cargar_programa, g_capacidad_formato, g_formato +1 | CostoOportunidad, EnergiaProductoLinea, cambiar_estado_lote +10 | Formatos cerámicos | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.HistorialPlanes | 260 | .13+.14 NONE | TR_HistorialPlanes_inmutable, cerrar_lote, modificar_programa +1 | TR_HistorialPlanes_inmutable, modificar_programa | Cambios de plan (inmutable) | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.LoteEquipoMes | 2729 | .38+.13 NONE | TR_ProduccionLoteEquipo_inalterable, cerrar_lote, corte_mes +1 | EnergiaProductoLinea, LoteMes, TR_ProduccionLoteEquipo_inalterable +3 | Energía y marcha por lote, mes y equipo | dejar | 0 | sellado con hash | lo escribe archivar_cierre_mes |
| produccion.Lotes | 95 | .07+.35 NONE | TR_ProduccionLotes_no_borrar, cambiar_estado_lote, cargar_programa +5 | CostoOportunidad, EnergiaProductoLinea, ob_bandas_grafica +22 | Lotes programados | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.PreciosProducto | 9 | .07+.07 NONE | g_precio_producto | CostoOportunidad, ob_series_grafica, g_precio_producto | Precio por m2 | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.Productos | 8 | .07+.07 NONE | cargar_programa, g_producto, modificar_programa | EnergiaProductoLinea, ob_bandas_grafica, cambiar_estado_lote +7 | Productos | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| produccion.ProgramasMensuales | 7 | .07+.07 NONE | cargar_programa, modificar_programa | TR_ProduccionLotes_plan_inmutable, cargar_programa, modificar_programa | Cabecera del programa mensual | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Balizas | 71 | .07+.07 NONE | g_baliza | asignar_baliza, g_baliza | Balizas BLE | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Cajas | 60 | .07+.28 NONE | actualizar_sesiones_marcha, detectar_cambios_estado, detectar_paros_y_advertencias +11 | AlarmaLecturasSinIdentificar, Bandeja, actualizar_sesiones_marcha +52 | Cajas de control con ESP32 | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.CodigosFallaInversor | 10 | .07+.07 NONE | g_codigo_falla, recibir_lote_ventanas_5min | detectar_interrupciones, g_codigo_falla, recibir_lote_ventanas_5min | Códigos de falla por modelo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.EventosRed | 2 | .07+.21 NONE | clasificar_paro, TR_EventosRed_no_borrar, detectar_interrupciones | Bandeja, actualizar_sesiones_marcha, detectar_paros_y_advertencias +6 | Cortes de energía/red | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Inversores | 240 | .07+.21 NONE | TR_Inversores_no_borrar, asignar_inversor_toma, configurar_toma +1 | AlarmaLecturasSinIdentificar, Bandeja, actualizar_sesiones_marcha +38 | Inversores por caja | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.LecturasInversor5min | 3999287 | 264.95+151.08 PAGE | recibir_lote_ventanas_5min | actualizar_sesiones_marcha, detectar_cambios_estado, detectar_paros_y_advertencias +27 | Lectura de 5 min por inversor | dejar | 0 (teórico <15 MB) | quitar columnas rompe restaurar copias | entra: archivo, conteo, huella |
| red.LecturasNodo5min | 1857228 | 55.45+59.95 PAGE | recibir_lote_ventanas_5min | detectar_cambios_estado, detectar_paros_y_advertencias, EnergiaProductoLinea +17 | Lectura de 5 min por caja | dejar | 0 | — | entra: archivo, conteo, huella |
| red.MapaRegistrosInversor | 19 | .07+.07 NONE | TR_MapaRegistrosInversor_no_borrar, g_mapa_registros | TR_MapaRegistrosInversor_no_borrar, g_mapa_registros | Registros Modbus por modelo | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.ModelosInversor | 2 | .07+.07 NONE | g_modelo_inversor | ob_arbol, g_codigo_falla, g_mapa_registros +6 | Modelos de inversor | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.PaquetesRecibidos | 16939 | 340.14+1.76 PAGE | recibir_lote_ventanas_5min | recibir_lote_ventanas_5min | Lote crudo comprimido recibido | dejar tabla; purgar crudo >14 días (falta proceso) + REBUILD | ~340 MB al 26/12 (120 MB hoy) | bajo: es crudo simulado; se pierde dedupe de reenvíos >14 d | no entra |
| red.PuntosAcceso | 2 | .07+.14 NONE | g_punto_acceso | g_punto_acceso | Puntos de acceso WiFi | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Sondas | 218 | .07+.07 NONE | TR_Sondas_no_borrar, dar_de_baja_sonda, editar_sonda +1 | TR_Sondas_no_borrar, asignar_sonda, dar_de_baja_sonda +8 | Sondas de temperatura | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Umbrales | 3 | .07+.07 NONE | TR_Umbrales_no_borrar, g_umbral_inversor | detectar_paros_y_advertencias, ob_tendencia_variable, resumen_estados +3 | Umbrales con vigencia | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| red.Variables | 41 | .07+.07 NONE | — | detectar_paros_y_advertencias, ob_tendencia_variable, g_plan_mantenimiento +7 | Catálogo de variables medidas | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| retencion.ArchivosMensuales | 6 | .07+.14 NONE | TR_ArchivosDetalle_no_borrar, archivar_cierre_mes, compilar_mes +3 | g_grafica_mensual, cerrar_lote, modificar_programa +11 | Cierres, archivos, huellas y copias | dejar | 0 | — | es el registro de cierres |
| seguridad.Auditoria | 7229 | 4.88+1.52 NONE | clasificar_cambio_estado, detectar_paros_y_advertencias, confirmar_horas_corridas +13 | ob_detalle_lote, activar_caja, nodo_historial +4 | Auditoría | dejar (PAGE opcional) | ~3 MB (supuesto) | bajo | no entra |
| seguridad.Permisos | 150 | .07+.21 NONE | g_permiso_accion, g_permisos_pestana, g_permisos_rol | g_permiso_accion, g_permisos_pestana, g_permisos_rol +4 | Permisos por rol/usuario | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| seguridad.Roles | 14 | .07+.07 NONE | g_rol | cargar_ordenes_sap, cambiar_opcion_captura, g_umbral_purga +14 | Roles | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| seguridad.UsuarioRoles | 19 | .07+.00 NONE | crear_usuario, g_usuario | cargar_ordenes_sap, cambiar_opcion_captura, g_umbral_purga +11 | Roles de cada usuario | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| seguridad.Usuarios | 22 | .07+.21 NONE | g_tecnico, cambiar_contrasena, crear_usuario +3 | clasificar_cambio_estado, gestionar_caso, ls_consola_bandeja +20 | Usuarios | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| sistema.Catalogos | 167 | .07+.07 NONE | g_catalogo_valor | clasificar_cambio_estado, clasificar_paro, detectar_paros_y_advertencias +15 | Catálogos generales | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| sistema.EquivalenciasLlaves | 19579 | 1.88+1.13 NONE | — | recibir_lote_ventanas_5min | Mapa de llaves del modelo viejo (GUID/código → número) | quitar tras mover Dispositivo/Toma (o borrar filas Paquete y el índice guid) | 1,1 MB índice; ~2,5 MB filas; todo 3 MB | medio: recibir_lote la lee | no entra |
| sistema.MigracionesAplicadas | 87 | .07+.07 NONE | — | — | Migraciones aplicadas | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| sistema.Parametros | 66 | .07+.14 NONE | detectar_cambios_estado, detectar_interrupciones, g_umbral_purga +2 | actualizar_sesiones_marcha, detectar_cambios_estado, detectar_paros_y_advertencias +17 | Parámetros con vigencia | dejar | 0 | unirla no ahorra y pierde FK/CHECK | no entra |
| sistema.TareasProgramadas | 282 | .13+.07 NONE | compilar_mes, ejecutar_purga | — | Bitácora de compilar/purgar | unir con seguridad.Auditoria (opcional) | 0,2 MB; -1 tabla | bajo: nadie la lee; cambia compilar_mes y ejecutar_purga | la escriben, no se archiva |

Total reservado: datos 710 MB, índices 227 MB (medido). Archivo de datos 2312 MB, usado 1205; log 3016 MB, usado 30.

## 2. Índices (medido; instancia arrancada 11/12/2026 04:17, 14 días con carga de demo: "0 usos" vale poco)
- Pesados: PK_LectInv5 265 MB; IX_LectInv5_equipo 85 (132k seeks); IX_LectInv5_inversor 66 (45k); PK_Nodo5 55; IX_Nodo_caja_recibido 38 (1.7k, recibir_lote); PK_Bloques 33; IX_Nodo_caja_instante 22 (6k). Todos se usan.
- Compresión: las 4 tablas mayores ya están en PAGE (todos sus índices; salvo UQ_Paquetes_caja_numero, 1,8 MB). No se corrió sp_estimate (condición no cumplida); columnstore sin estimar.
- Sin búsquedas ni recorridos y no únicos, todos <0,2 MB: IX_Paros_pendientes, IX_CasosGest_interv, IX_Bloques_marca (1,3 MB), IX_Bloques_sindato, IX_CorridasLote_sin_sellar, IX_Ciclos_motor. IX_Bloques_marca lo usaría el punto 34 (recalcular_estados_equipo, sin aplicar). Ahorro total ~2,5 MB: no compensa.
- UX únicos con 0 usos: hacen cumplir reglas, no se tocan. Solapado: IX_Permisos_rol es prefijo de UX_Permisos_objeto (rol_id), 0,07 MB. UX_MapaLlaves_guid 1,13 MB con 0 usos (se puede quitar, ningún módulo busca guid_viejo: supuesto sobre texto de recibir_lote).

## 3. red.PaquetesRecibidos (medido)
- 16.939 filas; PK 340 MB (IN_ROW 4.082 pág. + LOB 39.300 pág.); contenido_comprimido 304 MB (18,8 KB de media), numero_paquete 0,7 MB, resto despreciable.
- recibido_en 09/12 05:21 a 12/12 09:40; todas del mes 2026-12. Procedencia: 16.939 'LOTE-' (carga de minado con toma_num), 0 'N...' (formato de recibir_lote, ESP32 real). Los datos internos van de 01/07 a 11/12 (muestra de 5 paquetes).
- Escribe y lee solo red.recibir_lote_ventanas_5min (dedupe por caja+número, MAX(paquete_id)). Nadie borra. FK entrantes: 0. El backend (lecturasPrueba.ts) lee MAX(recibido_en) por caja: purgar todo deja ese dato vacío.
- Retención: sistema.Parametros CRUDO_RETENCION_DIAS=14 existe pero NINGÚN módulo de la base lo lee (búsqueda en los 183) y ejecutar_purga no toca esta tabla; la antigua sp_vx_purga_ejecutar (V020) lo hacía y no se portó. Hoy 6.059 filas ya tienen >14 días; las demás vencen en horas/1 día.
- Borrar no devuelve espacio: hace falta rebuild de la PK (LOB) y, si se quiere el archivo menor, shrink (no recomendado).

## 4. planta.BloquesEstado
- Filas (medido): R 1.554.704 (jul 566.288; ago 249.984; sep 241.920; oct 249.984; nov 173.288; dic 73.240), T 398 (jul 111, ago 75, sep 107, oct 85, dic 20; nov 0). No hay otras clases. R: marca=1 68.734, sin_dato 0.
- Escribe: ningún módulo de la base (solo planta.recalcular_estados_equipo, sin aplicar; el backend tramosEstado.ts avisa que falta). Se cargaron por minado (leído en código/supuesto).
- Lee T: calcular_resumen_diario_equipo y obtener_series_grafica (ambos filtran clase='T'). Lee R: solo detalle_filas_mes, ejecutar_purga (borra R), comparar_restauracion (cuenta R). Ninguna pantalla lee R.
- ¿R derivable de LecturasInversor5min? Las claves sí: muestra 01-07/09: 56.448 R, todas con lectura (equipo, instante); las lecturas de esos equipos son 66.528 filas (varios inversores por equipo, o instantes sin R: no comprobado). Los valores (ciclo, reg_enc, reg_enc_marca, marca) salen de una máquina de estados con semilla, intervenciones y umbrales: NO exactamente derivables con una consulta, y tras purgar las lecturas, imposible (leído en código).
- Sin R: detalle_filas_mes daría estados=0 y bajaría total (archivar_cierre_mes compara filas archivadas contra ese total: nov 1.218.708 = 699.820+345.600+173.288, medido; fallaría si se repite). ejecutar_purga: ese DELETE no borraría nada. comparar_restauracion: FILAS_DATOS esperado (archivos) incluye R; sobre la base actual no cuadraría; el archivo trae BloquesEstado y reimportar necesita la tabla. calcular_resumen y series: sin cambio. Quitar T: rompe resumen diario (min_encendido/apagado/evento) y bandas de gráfica; ahorro nulo. Punto 34 quedaría sin semilla.

## 5. sistema.EquivalenciasLlaves (medido)
- 19.579 filas, 3 MB. Usada solo por red.recibir_lote_ventanas_5min: entidad 'Dispositivo' (60 filas, dispositivo_codigo→caja) y 'Toma' (240, toma_num→inversor). Backend: ninguno. 'Paquete' 16.939 filas (87 %) y el resto (~2.340) no los lee ningún módulo. Contiene: entidad, guid_viejo, num_nuevo, tabla_vieja, codigo, creado_en. Antes de borrar: ver si scripts de minado/pruebas la usan (no comprobado) y si el firmware aún manda toma_num.

## 6. red.LecturasInversor5min (medido sobre 3.999.287 filas)
- 416 MB: PK 265, índices 151. 55,7 B por fila en PK (ya PAGE, 90 % lleno).
- Siempre NULL: anomalia_idx_m. Constantes en la demo: atraso_min=0, calidad=0, origen=2. Casi constantes: falla_bits=0 (2.794.594 de 2.794.615), muestras=300 (2.694.683).
- NULL en 1.204.672 filas: las columnas eléctricas (frec, corr, pot, contadores). corr_pico_arranque_ca solo 1.188 valores.
- No derivables: energia_wh coincide con pot_prom_w/12 (±1) solo en 1.943.889 de 2.794.615; frec min=max 98.744; temp y bus prom≠min/max siempre.
- Tipos: falla_bits (0-8), falla_codigo (0-10), alarma_codigo (0-4), corr_desv (0-30) cabrían en tinyint, pero con compresión PAGE el ahorro es ~0.
- Ahorro estimado (supuesto, no medido): quitar las 4 constantes/NULL ~0,5-1,5 B/fila = 3-8 MB; sonda_id (derivable por AsignacionesEquipo, pero está en INCLUDE de IX_equipo) ~8-12 MB y más JOINs; recortar INCLUDE: no sin probar planes. Con ESP32 real calidad/origen/atraso dejan de ser constantes. No recomendado.

## 7. Uniones
| candidata | veredicto | razón / riesgo | cierres |
|---|---|---|---|
| CausasParo → sistema.Catalogos | no | columnas propias y 7 FK; 0,1 MB | no |
| CodigosFalla/Modelos/MapaRegistros; FuncionesMotor/TiposEquipo | no | formas distintas, FK | no |
| PreciosRepuesto/PreciosProducto/CostosUnitarios | no | claves distintas, se pierden FK y UX de vigencia | no |
| ResumenDiarioCaja/Equipo | no | grano distinto; son lo que da velocidad | sí |
| RepuestosIntervencion/PersonalIntervencion | no | 1:N. PersonalIntervencion no la escribe nadie (39 filas, la lee series): revisar si sobra | no |
| CiclosMotor, CasosGestion (1:1 con avisos/paros) | no | clave polimórfica, se perdería FK | no |
| Secciones→Plantas/Sistemas, Roles/UsuarioRoles | no | FK, sin ganancia | no |
| TareasProgramadas → Auditoria | posible (-1) | sin lector; 2 escritores | la escriben compilar/purga |
| EquivalenciasLlaves → columnas en Cajas/Inversores | sí (-1) | toca recibir_lote | no |

Meta de 37 tablas: exigiría quitar ~31 tablas, casi todas de 64-200 KB con FK. No ahorra peso (todas las <0,5 MB suman pocos MB) ni tiempo. Reducción honesta: 68 → 66.
La lentitud de ~2 s no se midió aquí; el número de tablas no la explica (supuesto).

## Cierres (medido vs. lo informado)
- En VERTEX_V2 local, retencion.ArchivosMensuales tiene solo 6 filas, todas de 2026-11: COMPILACION en estado COMPILADO y 5 DATOS_5MIN con copia Drive, sin copia USB ni purga. No hay registro de cierres jul-oct con 4 copias (puede estar en otro lado: confirmar).
- Entran en archivos/huella: red.LecturasInversor5min, red.LecturasNodo5min (todas las columnas, por consulta SELECT) y planta.BloquesEstado clase R (retencion.service.ts, TABLAS). Cuentan en comparación: esas tres + ResumenDiarioEquipo/Caja (equipo_num, caja_num, seg_marcha, arranques, kwh, muestras, fecha) + ArchivosMensuales.filas. Cambiar columnas de esas tres rompe la restauración.
