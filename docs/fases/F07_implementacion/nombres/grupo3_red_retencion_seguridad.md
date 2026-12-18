# Grupo 3 · red, retencion, seguridad (revisión de nombres, 17/12/2026, sin aplicar)

Nombre actual = sin prefijos/sufijos técnicos (`sp_vx_`, `fn_vx_`, `vw_`, `_v2`), esquema del módulo. «igual» = se queda tal cual en el esquema indicado.

| Tipo | Nombre actual | Qué hace (una línea) | Nombre propuesto o «igual» | Razón del cambio |
|---|---|---|---|---|
| función | red.conexion_en | Foto en un instante: cada equipo activo y el inversor/caja donde se leyó su sonda por última vez | red.conexion_en_instante | «en» solo es vago; dice de qué momento habla |
| función | red.conexion_en_equipo | Igual que la anterior pero solo para un equipo | red.conexion_en_instante_de_equipo | Mismo criterio |
| función | red.corrida_cajas | Detalle por caja de una corrida (tramo) de producción, desde los resúmenes diarios | produccion.detalle_corrida_por_caja | Es de producción (corridas de lote), no de red; nombre sin verbo vago |
| función | red.corrida_ceros | Por corrida: una fila por CERO, caja y rol en la ventana real | produccion.detalle_corrida_por_cero | Igual: módulo producción |
| función | red.lecturas_equipo | Lecturas de un equipo en un rango como filas (variable, valor, instante) | igual | |
| función | red.lecturas_equipo_conexion | Lecturas de un equipo con la conexión (inversor, caja, motor) vigente en cada instante | igual | |
| función | red.resumen_caja_calc | Calcula el resumen diario por caja para un rango de días UTC | red.calcular_resumen_diario_caja | «calc» ambigua; acción con verbo; aclara que es diario |
| función | red.tomas_equipo_en | Todas las tomas (inversores) donde un equipo está conectado en un instante | red.tomas_de_equipo_en_instante | Más claro |
| función | red.umbral | Umbral vigente de una variable para un inversor (inversor > modelo > general) | red.umbral_vigente | Dice que es el vigente |
| procedimiento | red.caja_activar | Enciende una caja (solo administrador, audita) | red.activar_caja | Verbo primero |
| procedimiento | red.baliza_asignar | Pega una baliza móvil a un CERO o la retira | red.asignar_baliza | Verbo primero |
| procedimiento | red.inversor_asignar_toma | Pone un inversor en una toma de una caja activa con su equipo y motor | red.asignar_inversor_toma | Verbo primero |
| procedimiento | red.nodo_asignar_caja | Pone un ESP32 (MAC) como el ESP32 de una caja | red.asignar_nodo_caja | Verbo primero |
| procedimiento | red.sonda_asignar | Asigna una sonda a un CERO y a una función de motor | red.asignar_sonda | Verbo primero |
| procedimiento | red.opcion_captura_cambiar | Cambia la opción de captura A/B | red.cambiar_opcion_captura | Verbo primero |
| procedimiento | red.toma_configurar | Agrega o quita una toma (inversor) de una caja | red.configurar_toma | Verbo primero |
| procedimiento | red.sonda_baja | Da de baja una sonda y cierra su asignación | red.dar_de_baja_sonda | Verbo primero |
| procedimiento | red.caja_desactivar | Apaga una caja | red.desactivar_caja | Verbo primero |
| procedimiento | red.sonda_desasignar | Cierra la asignación abierta de una sonda | red.desasignar_sonda | Verbo primero |
| procedimiento | red.dispositivo_credencial | Devuelve MAC/hash de clave para autenticar un dispositivo de captura | red.obtener_credencial_dispositivo | Sin verbo no dice que consulta |
| procedimiento | red.caja_editar | Edita las observaciones de una caja | red.editar_caja | Verbo primero |
| procedimiento | red.sonda_editar | Edita el alias de una sonda | red.editar_sonda | Verbo primero |
| procedimiento | red.baliza_guardar | Alta o edición de una baliza BLE | red.guardar_baliza | Verbo primero |
| procedimiento | red.caja_guardar | Alta o edición de una caja | red.guardar_caja | Verbo primero |
| procedimiento | red.mapa_registros_guardar | Guarda el mapa de registros Modbus de un modelo (versionado) | red.guardar_mapa_registros | Verbo primero |
| procedimiento | red.modelo_inversor_guardar | Alta o edición de un modelo de inversor | red.guardar_modelo_inversor | Verbo primero |
| procedimiento | red.umbral_inversor_guardar | Cambia un umbral por modelo o inversor con vigencia | red.guardar_umbral_inversor | Verbo primero |
| procedimiento | red.opcion_captura_leer | Devuelve la opción de captura vigente (A/B) | red.leer_opcion_captura | Verbo primero |
| procedimiento | red.nodos_listar | Lista los ESP32 (uno por caja) | red.listar_nodos | Verbo primero |
| procedimiento | red.sondas_listar | Lista las sondas con su asignación abierta | red.listar_sondas | Verbo primero |
| procedimiento | red.nodo_historial | Historial de ESP32 de una caja o de una MAC | igual | Ya es claro sin verbo |
| procedimiento | red.caja_detalle_obtener | Detalle de una caja (4 conjuntos) | red.obtener_detalle_caja | Verbo primero; «detalle de caja» en orden natural |
| procedimiento | red.inversor_registrar | Registra un inversor o edita sus datos si la serie existe | red.registrar_inversor | Verbo primero |
| procedimiento | red.nodo_registrar_editar | Solo EDITA los datos del ESP32 de una caja (ya no registra) | red.editar_nodo | El nombre actual miente: no registra |
| procedimiento | red.postura_registrar | Registra un evento de postura de un CERO según la baliza | red.registrar_postura | Verbo primero |
| procedimiento | red.sonda_registrar | Registra una sonda nueva (ROM 16 hex) | red.registrar_sonda | Verbo primero |
| procedimiento | red.resumen_estados_sin_lecturas | Auxiliar de resumen_estados: devuelve conjuntos vacíos si el equipo no tiene lecturas de motor | red.resumir_estados_sin_lecturas | Verbo; ver duda 3 (módulo) |
| procedimiento | red.nodo_retirar_caja | Solo responde error 50400: el ESP32 ya no se retira de la caja | igual | Candidato a eliminarse (ver duda 4) |
| procedimiento | red.sonda_historial | Historial de asignaciones de una sonda | igual | Ya es claro sin verbo |
| vista | red.LecturasInversor | Lecturas de inversor de 5 min en unidades reales | igual | |
| vista | red.NodoEquiposVigente | Equipos vigentes por nodo/caja | igual | |
| vista | red.ResumenMensualCaja | Resumen mensual por caja agregado desde el diario | igual | |
| tabla | red.Balizas | Balizas BLE con acelerómetro | igual | |
| tabla | red.Cajas | Cajas (incluye su ESP32: mac, clave) | igual | |
| tabla | red.EventosRed | Eventos de red (caídas, reconexiones) | igual | |
| tabla | red.Inversores | Inversores por caja/posición | igual | |
| tabla | red.LecturasInversor5min | Lecturas de inversor cada 5 min (tabla ancha) | red.LecturasInversor5Min | Mayúscula en Min (norma del usuario) |
| tabla | red.LecturasNodo5min | Lecturas de señal/red de cada ESP32 cada 5 min | red.LecturasNodo5Min | Igual |
| tabla | red.MapaRegistrosInversor | Registros Modbus por modelo y variable | igual | |
| tabla | red.ModelosInversor | Modelos de inversor (marca, protocolo) | igual | |
| tabla | red.Paquetes | Paquetes recibidos de cada ESP32 (estado, contenido comprimido) | red.PaquetesRecibidos | «Paquetes» solo es vago |
| tabla | red.Sondas | Sondas DS18B20 | igual | |
| tabla | seguridad.PuntosAcceso | Puntos de acceso Wi-Fi de la planta (BSSID, lado) | red.PuntosAcceso | Es red Wi-Fi, no seguridad |
| procedimiento | seguridad.punto_acceso_guardar | Alta o edición de un punto de acceso Wi-Fi | red.guardar_punto_acceso | Módulo red + verbo primero |
| función | retencion.detalle_filas_mes | Filas de detalle de 5 min que hay en la base para un mes | igual | |
| función | retencion.modo_demo | Interruptor demo (MODO_DEMO_SIN_SELLO) que leen los triggers de no borrar | sistema.modo_demo_activo | Es del sistema; «activo» aclara que devuelve sí/no |
| procedimiento | retencion.guardado_aplicar | Integra los parámetros de guardado con la retención (simula o aplica) | retencion.aplicar_guardado | Verbo primero |
| procedimiento | retencion.cierre_mes_archivar | Pasa un mes de COMPILADO a ARCHIVADO si las copias y la restauración están verificadas | retencion.archivar_cierre_mes | Verbo primero |
| procedimiento | retencion.restauracion_comparar | Compara el mes restaurado con la base (diferencias) | retencion.comparar_restauracion | Verbo primero |
| procedimiento | retencion.compilacion_datos | Datos de una línea y un mes compilado para gráfica y CSV | retencion.obtener_datos_compilacion | Sin verbo no dice que consulta |
| procedimiento | retencion.compilacion_mensual | Compila un mes cerrado antes de archivar y purgar | retencion.compilar_mes | Verbo primero |
| procedimiento | retencion.purga_ejecutar | Purga el detalle de 5 min de meses archivados | retencion.ejecutar_purga | Verbo primero |
| procedimiento | retencion.retencion_umbral_guardar | Cambia el umbral de purga (% de disco) | retencion.guardar_umbral_purga | Verbo primero; «umbral» solo es vago |
| procedimiento | retencion.archivo_mensual_listar | Lista los archivos mensuales y sus copias | retencion.listar_archivos_mensuales | Verbo; plural |
| procedimiento | retencion.compilaciones_listar | Un mes por fila con estado de compilación/purga | retencion.listar_compilaciones | Verbo primero |
| procedimiento | retencion.espacio_obtener | Espacio usado de la base y del disco | retencion.obtener_espacio_disco | Verbo primero; dice disco |
| procedimiento | retencion.resumen_diario_recalcular | Recalcula los resúmenes diarios de equipo y caja para un rango de días | retencion.recalcular_resumen_diario | Verbo primero (ver duda 5) |
| procedimiento | retencion.archivo_mensual_registrar | Registra el archivo comprimido de un mes (datos o gráfica) | retencion.registrar_archivo_mensual | Verbo primero |
| procedimiento | retencion.copia_archivo_registrar | Registra/actualiza la copia de un archivo en un destino (Drive, correo, USB) y su huella | retencion.registrar_copia_archivo | Verbo primero |
| procedimiento | retencion.restablecer_demo | Borra los datos de uso de la demo y deja lo sembrado | sistema.restablecer_demo | Es del sistema/demo, no de retención |
| tabla | retencion.ArchivosDetalle | Un archivo por mes/línea/tipo con huella y copias; la fila COMPILACION lleva el estado del mes | retencion.ArchivosMensuales | «Detalle» es vago; guarda archivos mensuales (ver duda 2) |
| tabla | retencion.schema_migrations | Registro de migraciones aplicadas | sistema.MigracionesAplicadas | Es del sistema; inglés y snake_case |
| tabla | retencion.GraficasGuardadas | Gráficas guardadas: vistas de usuario y SVG mensual | graficas.GraficasGuardadas | Módulo graficas |
| tabla | retencion.MapaLlaves | Equivalencia llave vieja (guid) a número nuevo de la migración | sistema.EquivalenciasLlaves | Del sistema; nombre más claro |
| tabla | retencion.TareasProgramadas | Tareas de compilación/purga con su historial de ejecuciones | igual | Se queda en retención (ver duda 1) |
| función | seguridad.nivel_pestana | Nivel efectivo del usuario en una pestaña (NO/VER/EDITAR) | igual | |
| procedimiento | seguridad.usuario_area_asignar | Asigna o quita una sección (antes «área») a un usuario | seguridad.asignar_usuario_seccion | Verbo primero; «área» ya es «sección» |
| procedimiento | seguridad.auditar | Registra una fila en Auditoria (auxiliar) | igual | Ya es verbo |
| procedimiento | seguridad.equipo_rol_cambiar | Cambia el rol PRINCIPAL/RESERVA de un equipo con historial | planta.cambiar_rol_equipo | Es de planta/equipos, no de seguridad |
| procedimiento | seguridad.password_cambiar | El usuario cambia su propia clave (recibe el hash) | seguridad.cambiar_contrasena | Verbo primero; inglés a español |
| procedimiento | seguridad.usuario_crear | Crea un usuario con rol y clave temporal | seguridad.crear_usuario | Verbo primero |
| procedimiento | seguridad.permiso_guardar | Pone o quita un permiso de un rol o usuario | seguridad.guardar_permiso | Verbo primero |
| procedimiento | seguridad.permisos_pestana_guardar | Guarda nivel NO/VER/EDITAR de pestañas para un usuario | seguridad.guardar_permisos_pestana | Verbo primero |
| procedimiento | seguridad.permisos_rol_guardar | Guarda nivel de pestañas para un rol (matriz JSON) | seguridad.guardar_permisos_rol | Verbo primero |
| procedimiento | seguridad.rol_guardar | Alta o edición de un rol | seguridad.guardar_rol | Verbo primero |
| procedimiento | seguridad.usuario_guardar | Edita nombre, correo, rol y activo de un usuario | seguridad.guardar_usuario | Verbo primero |
| procedimiento | seguridad.auditoria_listar | Lista el registro de cambios (auditoría + cambios de estado) | seguridad.listar_auditoria | Verbo primero |
| procedimiento | seguridad.permisos_pestana_listar | Matriz usuario por pestaña | seguridad.listar_permisos_pestana | Verbo primero |
| procedimiento | seguridad.login_obtener_usuario | Usuario para el login con su estado de bloqueo | seguridad.obtener_usuario_para_login | Verbo primero; claro |
| procedimiento | seguridad.login_registrar_resultado | Registra éxito/fallo de comprobar clave y aplica el bloqueo temporal | seguridad.registrar_resultado_login | Verbo primero; orden natural |
| procedimiento | seguridad.password_restablecer_admin | Un administrador asigna una clave temporal a otro usuario | seguridad.restablecer_contrasena_por_admin | Español; claro quién lo hace |
| procedimiento | seguridad.resumen_diario_control | Control nocturno: recalcula los resúmenes diarios en memoria y los compara con los guardados | retencion.controlar_resumen_diario | Es del resumen diario/retención, no de seguridad; verbo primero |
| procedimiento | seguridad.actor_verificar | Verifica que el actor sea usuario activo con alguno de los roles dados y audita el denegado | seguridad.verificar_actor | Verbo primero |
| procedimiento | seguridad.permiso_seccion_verificar | Devuelve las secciones que puede ver un usuario | seguridad.listar_secciones_permitidas | Devuelve lista, no «verifica» un sí/no |
| tabla | seguridad.Auditoria | Registro de cambios (quién, qué, antes/después) | igual | |
| tabla | seguridad.Permisos | Permisos por rol o usuario (pestaña, acción o sección) con nivel | igual | |
| tabla | seguridad.Roles | Roles de usuario | igual | |
| tabla | seguridad.Secciones | Secciones (antes áreas) de la planta que limitan lo que ve cada usuario | planta.Secciones | Es de planta (se crea en V050 planta); seguridad solo las referencia |
| tabla | seguridad.UsuarioRoles | Rol(es) de cada usuario | igual | |
| tabla | seguridad.Usuarios | Usuarios (hash de clave, bloqueo, último acceso) | igual | |

## Dudas para el usuario
1. TareasProgramadas guarda compilaciones/purgas y su historial de ejecución: se deja en retención (alternativa: sistema).
2. ArchivosDetalle → ArchivosMensuales: la fila de tipo COMPILACION es el estado del mes, no un archivo; si prefiere, nombre más amplio (EstadoYArchivosMensuales) o dividir en dos tablas.
3. resumen_estados_sin_lecturas es auxiliar de resumen_estados (otro grupo): el módulo final lo decide quien revise ese.
4. nodo_retirar_caja solo devuelve error; conviene eliminarla (y su ruta en el backend) en lugar de renombrarla.
5. resumen_diario_recalcular / controlar_resumen_diario / calcular_resumen_diario_caja trabajan el resumen diario (retención/energía/produccion): decidir si todo el resumen diario va en un solo módulo.
6. El backend y el frontend llaman a estos nombres: cualquier renombre exige actualizar las llamadas (grep por nombre) en el mismo cambio.
