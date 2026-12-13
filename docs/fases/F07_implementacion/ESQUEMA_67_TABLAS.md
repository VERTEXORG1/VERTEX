# Esquema saneado de VERTEX · 67 tablas (+4 de minado)

Acordado con el usuario grupo por grupo el 12/12/2026 (24.ª conversación). Solo diseño: la base no se ha tocado.
Base actual: `VERTEX_PRUEBA` (124 tablas, 153 procedimientos), igual en local y en el servidor.

## Reglas generales
- Guardado: crudo N días (`Paquetes`), detalle de 5 min con cortes configurables (`15,FIN`, `10,20,FIN`) y M meses,
  `ResumenDiarioEquipo` y `ResumenDiarioCaja` para siempre. Parámetros en `Parametros`.
- La sonda (huella de 64 bits, una por motor) identifica al equipo; un CERO doble tiene 2 sondas.
- Jerarquía: Planta → Sección → Sistema → Tramo → Equipo. La caja es el ESP32.
- Sellos, huellas y triggers de inalterable se conservan, apagados por el interruptor de modo demo (dec. 115).
- Datos se migran con la migración; sin re-minado.
- Decisiones por reescribir: 11, 12, 16, 39, 106, 113; ampliar 107; 13 y 14 siguen por corte.

## Lecturas (4)
| Tabla | Campos |
|---|---|
| Paquetes | paquete_id · caja_num · numero_paquete_esp32 · recibido_en · num_registros · estado · contenido_comprimido |
| LecturasInversor5min | **PK (instante, inversor_num)** · sonda_id · equipo_num · estado · seg_marcha · arranques · muestras · estado_bits · falla_bits · frec ref/prom/min/max/cambios · corr prom/min/max/desv/pico_arranque · tension salida · bus_dc prom/min · pot prom/max · par prom · sobrecarga max · energia_wh · contadores (kWh, horas oper, horas vent, arranques) · t_disipador_max · falla_codigo · alarma_codigo · temp_motor prom/max · anomalia_idx · atraso_min · calidad · origen |
| LecturasNodo5min | instante · caja_num · recibido_en · rssi prom/min · bssid · canal · reconexiones · seg_sin_red · causa_reinicio · uptime · cola · modbus_errores · latencia · heap_libre · t_nodo · v_alim · bateria · piezas (por 5 min) · obs_suma_ms · origen |
| LecturasMedidorEnergia | medidor_codigo · alcance · sistema · desde · hasta · kwh · fuente · registrado_por (absorbe MedidoresEnergia) |

## Planta (11)
| Tabla | Campos |
|---|---|
| Plantas | planta_num · codigo · nombre · ciudad · zona_horaria · moneda · opera_24_7 · activa |
| Secciones | seccion_id · planta · codigo · nombre (5) · orden · activa |
| Sistemas | sistema_id · seccion · tipo (transporte/proceso/almacenamiento) · codigo · nombre · numero · alimenta_a · lado · centro_costo · plano (x, y, ancho, largo) · activo |
| Tramos | tramo_id · sistema · orden · tipo (tramo de línea, banda, ducto, surtidor, mesa) · codigo · nombre · longitud_m · velocidad_nominal · m_min_por_hz · activo |
| Ubicaciones | ubicacion_id · planta · seccion (opc.) · codigo · nombre · tipo · referencia · plano · activa |
| Cajas | caja_num · sistema · tramo · posicion · codigo · riel · sensor_piezas · activa · observaciones · mac · clave_hash · firmware · intervalo_envio_min · instalada_en |
| Inversores | inversor_num · caja · posicion_en_caja · direccion_modbus · modelo · serie · kw · corriente nominal/programada · firmware · tiene_toma · guardamotor · conectado · activo |
| ModelosInversor | marca · modelo · protocolo · funciones_modbus · baudios · paridad · notas · activo |
| MapaRegistrosInversor | modelo · variable · registro · registro_alto · tipo_dato · escala · columna_lectura · confirmado · vigencia |
| PuntosAcceso | nombre · bssid · planta · ubicacion · lado · activo |
| Balizas | baliza_id · mac · modelo · pila (tipo, fecha, %) · estado · ultima_senal · ultima_ubicacion · es_referencia · ubicacion (solo la fija) |

## Equipos (9)
| Tabla | Campos |
|---|---|
| Equipos | equipo_num · codigo · nombre · tipo · sistema/tramo propios (solo fijos) · fabricante · modelo · serie · año · tiene_postdata · revisar_antes_uso · calculo (ultimo, pendiente_desde, version) · activo |
| Motores | motor_id · codigo · funcion · fabricante · modelo · kw · rpm · corriente/tension/frecuencia nominales · polos · fp · eficiencia · factor_servicio · tiene_reductor · activo |
| Sondas | sonda_id · huella_64 · alias · estado · alta (fecha, quien) · baja (fecha, motivo, quien) |
| TiposEquipo | codigo · grupo · es_movil · usa_roles · prefijo · motores_esperados · sondas_esperadas · activo (absorbe PerfilesEquipo) |
| FuncionesMotor | tipo_equipo · funcion · nombre · activo (absorbe PerfilesEquipoFuncion) |
| Componentes | componente_id · repuesto · serie · descripcion · estado |
| Variables | variable_num · codigo · nombre · unidad · tipo_dato · escala · columna_lectura · fuente · es_acumulador · es_diagnostico · ajustes · estado |
| AsignacionesEquipo | equipo · objeto (motor/sonda/baliza/componente) · cual · funcion · desde · hasta · motivo · quien · intervencion |
| MovimientosEquipo | equipo · destino (inversor o ubicacion) · motor_id (motor conectado al inversor en el tramo; NULL si no aplica) · rol · desde · hasta · fuente · confianza · quien |

## Eventos (8)
SesionesMarcha · Eventos (inversor + postura) · EventosRed (energía, tensión, Wi-Fi; dueña única dec. 49) · Paros · CausasParo ·
CambiosEstado (Bandeja) · BloquesEstado · CiclosMotor. Campos: ver `ESTADO.md` y la conversación 24.ª (se conservan los actuales,
con toma → inversor y linea → sistema).

## Producción (11)
ProduccionLotes · CorridasLote (+ m² primera/segunda/tercera/rotura) · ProduccionLoteCierre · ProduccionLoteEquipo · HistorialPlanes
(lote, programa y orden de mantenimiento; inmutable) · ProgramasMensuales · ProduccionProductos (solo nombre, activo) ·
ProduccionFormatos · PreciosProducto · CalendarioSistemas · CapacidadFormato. ProduccionLoteMes pasa a consulta.

## Mantenimiento (8)
PlanesMantenimiento (base días/horas/condición: variable, límite, duración) · Intervenciones (+ fecha_programada_sap,
fecha_sugerida_vertex, fechas reales, horas_reales_al_ejecutar, condición) · IntervencionPersonal · IntervencionRepuestos
(+ cantidad_programada, cantidad_usada) · CargasOrdenesMant (Excel SAP) · Repuestos (absorbe TiposComponente) · PreciosRepuesto ·
(Personal pasa a Usuarios: se cuenta en Seguridad) → 7 propias + Personal fusionada.

## Energía y Retención (6)
CostosUnitarios (absorbe TarifasEnergia) · ResumenDiarioEquipo · ResumenDiarioCaja · ArchivosDetalle (4 copias como columnas) ·
TareasProgramadas · GraficasGuardadas.

## Seguridad y Configuración (10)
Usuarios (absorbe Personal: puede_entrar, rol_personal, especialidad) · Roles · UsuarioRoles · Permisos (rol o usuario, pestaña o
acción, sección, nivel) · Auditoria · Parametros (ConfiguracionSistema + ConfiguracionCalculo + ParametrosHistorial) · Catalogos
(absorbe AuditoriaAcciones) · Umbrales · CodigosFalla · schema_migrations.

## Minado (4, solo demo)
MinadoCorrida · MinadoFila · MinadoError · MinadoChequeo.

Conteo exacto: 4 + 11 + 9 + 8 + 11 + 7 + 6 + 10 = **66** (Personal se fusionó en Usuarios; el «67» de la conversación lo contaba dos veces). Más 4 de minado.
