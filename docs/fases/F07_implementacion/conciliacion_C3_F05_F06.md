# Conciliación del boceto C3 (aprobado 04/12/2026) con F05 (diccionario y V017–V028) y F06 (charter)

Solo lectura. Fuentes: `docs/fases/F07_implementacion/boceto_C3/boceto_C3_aprobado_04dic.html` (texto visible, datos JS y el mapa `MODELO` que el propio boceto declara por pestaña), `diccionario_de_datos.md`, `migraciones_en_papel.md`, F05 y F06 `ESTADO.md`, `charter_del_proyecto.md`. Las decisiones cerradas del 04/12 no se cuestionan.
Convención: `OK` = F05 lo respalda tal cual; `FALTA-n` = ver §1.9 (propuesta mínima y migración); `[DUDA]` = no se decide con los documentos (§1.10).

---

## 1. Pestaña por pestaña: dato o acción del C3 → F05

### 1.0 Cabecera y barra (todas las pestañas)

| Elemento del C3 | Respaldo en F05 |
|---|---|
| Reloj, «Actualizado hh:mm» cada 5 min | OK: «ahora» = última llegada de datos (dic. §0) |
| Anillo DISCO (25,7 %), «Espacio usado 2,57 de 10 GB», aviso 80 % / purga a 50 % | OK: `sp_vx_espacio_obtener` (V016), `retencion_umbral_pct`; S0 lo lleva a 10 GB |
| Anillo BATERÍA (68 % solo en L1-C01; «no aplica» en las demás; aviso al 30 %) | FALTA-12 (F05 deshabilita `NIVEL_BATERIA` y renombra `BATERIA_AVISO_PCT`) |
| Lente «En vivo / Nov 2026 · archivo / Oct 2026 · archivo» y banner «Mes cerrado…» | `CompilacionesMensuales`, `ArchivosMensuales`, `ResumenMensual*`, `EstadoTramos`; el origen de la tendencia de un mes purgado es [DUDA-1]; alcance del lente [DUDA-2] |
| Usuario fijo `#usr`, «Ver como» rol, Oscuro/Claro, Movimiento | Interfaz; el rol vive en `Usuarios`/`Roles` existentes |
| Búsqueda de CERO por número | OK: `Equipos.codigo` |
| Pestañas visibles por rol (7 roles) | FALTA-9 |

### 1.1 Dashboard (un CERO; sin subpestañas)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Árbol: Zona de esmaltado › Líneas › CEROS con punto de estado; Fuera de línea (Banco 1/2, Disponibles) | `Lineas`, `Equipos`, `TomaInversorHistorial`, vista de lugar (FALTA-1), `EstadoTramos` |
| Selector Desde→Hasta, rango con datos | `EstadoTramos`, `LecturasInversor5min` (mes en curso). Meses purgados: [DUDA-1] |
| Dona de estados Encendido/Apagado/Evento/Mantenimiento/Sin señal, período I/II/III/Todo, unidades h/d/sem/mes | `EstadoTramos` (se queda 10 años), `CambiosEstado`, `CausasParo`. Ciclo = orden con `reinicia_ciclo = 1` (`IntervencionesMantenimiento`); vista de ciclo: FALTA-31 |
| Aro SAP (días del ciclo vs `planD`) y aro de horas reales (vs `planH`) | `PlanesMantenimiento` (`cada_dias`, `cada_horas`), `seg_marcha`. Valor del plan por horas: [DUDA-3] (C3 usa 1.500 h; F05 `HORAS_CICLO_OBJETIVO` = 2.160) |
| Producto/Estado/Línea/Sonda del encabezado de la dona | `ProduccionLotes`, `EstadoTramos`, `TomaInversorHistorial`, `AsignacionSondaCero` |
| 7 variables: Corriente, Frecuencia, Potencia, Voltaje, Temperatura, Sobrecarga, RSSI | `Variables` + columnas `corr_max_ca`, `frec_max_chz`, `pot_max_w`, `volt_sal_prom_dv`, `temp_motor_max_dc`, `sobrecarga_max_dpct` (`LecturasInversor5min`), `rssi_min_dbm` (`LecturasNodo5min`): OK |
| T1 impeller / T2 aspas (doble), línea «Nominal» | `TomaInversorHistorial.motor_id`, `Motores.corriente_nominal_a` (placa conocida ahora: FALTA-14) |
| Tendencia Resumen / Detalle | `LecturasInversor5min`; Resumen mensual = `ResumenMedicionHora` solo como paso intermedio (decidido) → [DUDA-1] |
| Tabla «Resumen del período (N)» 7/15/30 días/Todo (inicio, fin, duración, estado, regla al pasar el cursor) | `EstadoTramos` + regla de `CambiosEstado`/`SesionesMarcha`/`CalendarioLineas`: OK |
| Eventos de la dona: fallas oL1/oC/LF, RECALENTAMIENTO, SOBRECORRIENTE | `EventosInversor` + `CodigosFallaInversor`; `CambiosEstado.advertencia_valor_id` + `UmbralesInversor`: OK |
| «En vivo · última ventana»: frecuencia, corriente, potencia, voltaje, `seg_marcha` 300 s, horas del inversor, falla | `LecturasInversor5min` (`frec_prom_chz`, `corr_prom_ca`, `pot_prom_w`, `volt_sal_prom_dv`, `seg_marcha`, `horas_oper_contador`, `falla_codigo`): OK |
| Nodo: RSSI, mínimo del mes, paquetes, ventanas hoy `vRec/vEsp`, cola, errores Modbus, reinicios y causa | `LecturasNodo5min`, `PaquetesAdquisicion` (14 d), `ResumenMensualNodo`: OK |
| Batería del prototipo L1-C01 | FALTA-12 |
| «Ubicación de equipos» (plano, lados banco 1/2, cajas con CEROS, Banco 1/2/Disponibles; clic elige CERO) | `Lineas.lado_valor_id`, `CajasInversores`, `Tomas`; Bancos/Disponibles: FALTA-1 |

### 1.2 Planta (subpestañas Distribución · Lugares; vista de línea y de caja)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Franja: líneas activas, cajas con nodo (de 60), CEROS en toma (+ fuera de línea), en marcha, paquetes hoy | `CalendarioLineas`, `CajasInversores`, `Nodos`, `TomaInversorHistorial`, `PaquetesAdquisicion`: OK |
| Distribución: lado banco 1 (L1·L2·L6), lado banco 2 (L3·L4·L5), cajas, tomas, CEROS animados; pasillo Banco 1/Banco 2/Disponibles | `Lineas.lado_valor_id` OK; bancos y Disponibles: FALTA-1 |
| Leyenda «Señales» (Energía, CERO en marcha, ESP32, Wi-Fi) | `InterrupcionesEnergiaRed`, `EstadoTramos`, `Nodos.ultimo_contacto`: OK |
| Vista de línea: tabla caja · toma · CERO · función · inversor (modelo/serie) · sonda · estado · nodo RSSI | `CajasInversores`, `Tomas`, `Inversores` (+`ModelosInversor`), `AsignacionSondaCero`, `LecturasNodo5min`: OK (el C3 rotula las funciones «impeller/aspas»; F05 `FuncionesMotor` = `BOMBA`/`AGITADOR`: solo etiqueta) |
| Sesión «huérfana» en una toma | `SesionesMarcha.estado = HUERFANA`: OK |
| Vista de caja con dibujo oficial: «Cambiar nodo», «+ Toma», «Trasladar sonda» | `AsignacionNodoCaja` (V012), `Tomas`, `AsignacionSondaCero`: OK. Procedimientos `sp_vx_caja_guardar`, `sp_vx_toma_configurar`, `sp_vx_sonda_asignar` (V017/V018): OK |
| Vista «Fuera de línea»: CERO · perfil A/B · estado (En mantenimiento, Reparado, Esperando repuesto, Revisar antes de usar) · horas desde mant. · día SAP · «Ubicación (MANUAL)» | `IntervencionesMantenimiento.estado/lugar`, `Equipos.revisar_antes_uso`, ubicación manual: FALTA-1 |
| Lugares: plano + árbol Cúcuta/Líneas/Línea n/Fuera de línea/Banco 1/Banco 2/Disponibles, «+ Lugar», «Mover equipo…» (destino Banco 1/2/Disponibles o caja·toma, con nota) | F05 tiene `ZonasPlanta` + `UbicacionesEquipo` **vacías**; el C3 las llama `Lugares`, `UbicacionesActivo`, `vw_EquipoLugarVigente`, `TIPO_LUGAR`, `sp_vx_lugar_guardar`: FALTA-1 |
| Calendario de línea que apaga L3/L5 | `CalendarioLineas`: OK |

### 1.3 Equipos (Resumen · Componentes · Motores y sondas · Toma, rol y lugar; ficha lateral)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Despiece del CERO A (doble) o B (simple); clic en pieza → ficha | `PerfilesEquipo` (`CERO_DOBLE`/`CERO_SIMPLE`; el C3 muestra «A/B»: etiqueta), `Componentes`, `TiposComponente`: OK |
| Resumen: dona 24 h «VERTEX N h» | `LecturasInversor5min.seg_marcha`: OK |
| Resumen: dona «Días calendario vs VERTEX» | `PlanesMantenimiento`, ciclo (FALTA-31), [DUDA-3] |
| 6 minigráficas (frecuencia, corriente, temp. motor, bus DC, potencia, anomalía), «cambios del operario: 3», «mín. 596 V a las 07:02», umbral 70 °C | `frec_cambios`/`EventosInversor.CAMBIO_FRECUENCIA`, `bus_dc_min_v`, `anomalia_idx_m`, `UmbralesInversor`: OK |
| Vida del equipo 30 d: lugar/toma, rol, marcha h/día, avisos, mantenimiento | `EstadoTramos`, `EquipoRolHistorial`, `CambiosEstado`, `IntervencionesMantenimiento`, lugar (FALTA-1): OK |
| Componentes: serie, desde, horas, no serializados (impeller, rodamientos, sellos…) | `Componentes`, `EquipoComponenteHistorial`; lista de §14.5: OK (+ sonda DS18B20: FALTA-15) |
| Pieza → «Dónde estuvo» y última orden | `EquipoComponenteHistorial`, `IntervencionesMantenimiento.tipo_componente_id`: OK |
| Motores y sondas: toma, inversor, sonda, motor, placa, reductor | `Motores`, `FuncionesMotor`, `AsignacionSondaCero`, `Inversores`. Placa «pendiente de fotos» en el C3 pero el mismo C3 trae Cemer y Techtop: FALTA-14 |
| Toma, rol y lugar + historial | `TomaInversorHistorial`, `EquipoRolHistorial`, lugar (FALTA-1) |
| Banner «Revisar antes de usar» + «Confirmar revisión» | `Equipos.revisar_antes_uso`; F05 solo lo apaga `sp_vx_intervencion_cerrar`: FALTA-30 |
| Campos editables de pieza (capacidad, diámetro, lubricante…) | Hoy `localStorage`: no hay columna; ver §2 |

### 1.4 Bandeja (Por revisar · Resueltos · Pareto)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Casos: advertencia (temperatura, corriente), paro (oC), nodo sin señal, sesión huérfana, corte de energía, bajón de tensión, «revisar antes de usar» | `CambiosEstado`+`advertencia_valor_id`, `Paros`, `InterrupcionesEnergiaRed`, `EventosTension`, `SesionesMarcha`, `Equipos.revisar_antes_uso`. No existe la lista unificada ni su estado «resuelto»: FALTA-11 |
| Filtros Tipo (Advertencias/Paros) y Línea | derivado |
| Dibujo del caso y gráfica (temp., arranque, nodo, corte…) | `LecturasInversor5min`, `EventosInversor`, `LecturasNodo5min`: OK (las gráficas de «arranque/pico» usan `corr_pico_arranque_ca`) |
| «De la señal al costo»: Paro → Causa → Equipo → Lote → m² perdidos × precio vigente = $ | `Paros.duracion`, `CapacidadLineaFormato.piezas_min`, `ProduccionFormatos.area_m2`, `ProduccionLotes`, `PreciosProducto`; vista de costo: FALTA-8. Calidad del precio: supuesto PRIMERA (anotar en V028) |
| Lista de causas (14) y «Seleccionar causa» / «Anotar causa» (causa elegida vs sugerida) | `CausasParo` (10) + `Paros.causa_sugerida_id/causa_id`; faltan causas: FALTA-11 |
| «Crear revisión» (tipo, causa, prioridad) | `IntervencionesMantenimiento` (`clase`, `paro_id`, `causa_id`); `prioridad`: FALTA-25 |
| «Mover» (equipo) | FALTA-1 |
| «Ver equipo →» / «Ver caja →» | navegación |
| Resueltos (historial) | `Paros.estado`, `clasificado_*`: OK |
| Pareto de causas, minutos de paro del mes, % acumulado | `Paros` × `CausasParo`: OK |
| Acción «Descartar» un paro propuesto | F05 tiene `DESCARTADO`; **el C3 no tiene el botón**: FALTA en C3 (§4, S8) |

### 1.5 Mantenimiento (Ciclo: SAP y horas · Órdenes · Repuestos)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Árbol «Más cerca de SAP» (día n de 90 y horas) y mapa de desgaste de 70 CEROS (aro días SAP, aro horas) | `PlanesMantenimiento`, ciclo (FALTA-31), `ResumenMensualEquipo`, `EstadoTramos`; [DUDA-3] |
| Franja: SAP ≈ 3 meses, uso real 480–720 h, plan por horas 1.500 h | `PlanesMantenimiento` (`CALENDARIO` 90 d; `HORAS`): [DUDA-3] |
| Texto «SAP pide el preventivo el dd/mm… llegará a ≈ N h» | cálculo sobre `cada_dias`, ritmo de `seg_marcha`: OK |
| «Programar orden SAP» | `IntervencionesMantenimiento` (`clase = PREVENTIVO`, `numero_sap`): OK |
| Recorrido de la última orden: retiro → banco → espera repuesto → trabajo → prueba → regreso | `retirado_en`, `espera_repuesto_min`, `trabajo_min`, `regreso_en`, `IntervencionPersonal`; «llega al banco»: FALTA-26 |
| Órdenes en 4 columnas (Abiertas, En banco, Esperando repuesto, Cerradas) | `estado` (`ABIERTA`, `EN_CURSO`, `ESPERA_REPUESTO`, `CERRADA`) + `lugar_zona_id` (En banco = `EN_CURSO` en Banco n): OK |
| Técnicos TEC-01… con horas-hombre | `Personal`, `IntervencionPersonal`: OK |
| Repuestos: código, nombre, tipo de componente, usados (mes), veces sin existencia | `Repuestos`, `IntervencionRepuestos.cantidad/sin_existencia`: OK |
| MTBF/MTTR, cumplimiento del preventivo (S8 y D5) | F05 lo respalda (`Paros.es_falla`, `IntervencionesMantenimiento`); **el C3 no lo dibuja** (§4, S8) |

### 1.6 Producción (Flujo · Calendario · Lotes y cierre · Pegar programa · Programa del mes)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Flujo: por línea, cinta piezas/min · formato | `CapacidadLineaFormato`, `ProduccionFormatos`: OK |
| Flujo: lote en curso, % avance, producto | `ProduccionLotes`, `ProduccionTramoM2`; el código visible `L1-2612-03` no es el `LT-00001` de F05: FALTA-4 |
| Flujo: m² por calidad (primera/segunda/tercera/rotura) en lotes en curso | `ProduccionTramoM2` solo tiene primera, segunda y rotura: FALTA-6 |
| Flujo: kWh de CEROS y kWh/m² con raya de promedio | `ProduccionTramos.kwh`, `vw_EnergiaProductoLinea`, `ResumenMensualLinea.kwh_por_m2`: OK |
| Línea apagada «sin lote, sin costo de oportunidad» | `CalendarioLineas.APAGADA_PROGRAMA`: OK |
| Calendario: A/P/X por día, sin solapes, marca de rotación, checkboxes de líneas activas por periodo, «Guardar periodo» | `CalendarioLineas`; **`sp_vx_calendario_lineas_guardar` no está en V023**: FALTA-16 |
| Lotes y cierre: lote, línea, producto, estado, m² censados, m² digitados, versión («v2 · corrige rotura»), «+ Abrir lote» (línea, producto, formato, inicio, m² meta) | `ProduccionLotes` (lote fuera de programa: `programa_id NULL`), `ProduccionLoteCierre` (versiones inmutables), `m2_programados` = «m² meta»: OK. **No hay formulario de cierre en el C3** (§4, S7) |
| Pegar programa: filas línea/producto/formato/desde/hasta/m² meta/piezas·min; vista previa, «validar solapes con el calendario» | `sp_vx_produccion_programa_cargar` (vista previa → resumen → confirmar), `ProgramasMensuales`: OK |
| Pegar programa: mes, fecha de lanzamiento, turnos/día, horas/turno, rendimiento esperado % | FALTA-3 |
| Programa del mes (confirmado 🔒): «Editar programa…» pide usuario, contraseña y motivo; bitácora (cuándo, quién, motivo, qué cambió) | F05: confirmado = inmutable y sin nueva carga. El C3 permite editar con reautenticación y registro: FALTA-2 |
| Columnas que F05 tiene y el C3 no muestra: `m2_stock`, `umbral_pct`, `m2_esperados`, `duracion_estimada_h`, fecha tentativa | ver §2 y §4 (S7) |

### 1.7 Energía y costos (Flujo de energía · Precios · Costo de oportunidad)

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Flujo: Red → consumo de equipos → línea → CEROS (ventiladores que giran si están en marcha); tooltip «CERO · kWh desde–hasta · ahora» | `ResumenMensualEquipo.kwh` (mes cerrado), `LecturasInversor5min.energia_wh` (mes en curso), `EstadoTramos` |
| Árbol/flujo «por línea → por CERO» de un mes cerrado | `ResumenMensualEquipo` no trae línea: FALTA-7 |
| «Por lote / producto»: lotes en curso y 4 terminados, solo CEROS de la línea del lote, desde que empezó hasta hoy o hasta que terminó | `ProduccionTramoCajas.kwh`, `ProduccionLoteCierre.kwh_ceros`: OK |
| «Valor del kWh vigente» ($, con candado `VER_COSTOS`) | `TarifasEnergia`, permiso `VER_COSTOS`: OK |
| «13,2 kV» (red del operador) | texto fijo del boceto; sin columna (opcional `Plantas`/parámetro) |
| Precios: árbol Línea → producto «fabrica ahora»; ficha del producto (lote, inicio, días y horas de recorrido, formato/área, piezas·min y m²/h, espesor, esmalte g/m², absorción, avance) | `ProduccionLotes`, `ProduccionFormatos`, `CapacidadLineaFormato`; espesor, esmalte y absorción: FALTA-5 |
| Precios: un «precio de venta por m²» + vigencia desde/hasta y valor del kWh con vigencia, «nunca se borra», gráfica de vigencias (estimado punteado / confirmado) | `PreciosProducto` (producto × formato × calidad), `TarifasEnergia`, `es_estimado`: OK. El C3 muestra **un** precio por línea (sin calidad) y no muestra el IVA 19 % (`IVA_PCT`): FALTA-24 |
| Costo de oportunidad: min parados × piezas/min × m²/pieza = m² × precio vigente = $, por línea y total; línea apagada no suma | `Paros.detiene_linea`, `CapacidadLineaFormato`, `area_m2`, `PreciosProducto`; la vista `vw_CostoOportunidad` que nombra el C3 no existe: FALTA-8 |
| Candado «tu rol no ve pesos» | `VER_COSTOS` (V028): OK |

### 1.8 Red y nodos; Administración

| Dato / acción del C3 | Tabla o procedimiento F05 |
|---|---|
| Red: franja nodos, con señal, señal débil (< −75 dBm), ventanas recibidas hoy (99,2 %), meta −67 dBm | `LecturasNodo5min`, `ResumenMensualNodo`; las dos constantes −75 y −67 no son parámetros: FALTA-13 |
| Topología nodo → AP-1/AP-2 → servidor; paquetes viajando | `LecturasNodo5min.bssid`, `canal`; no hay tabla de puntos de acceso con nombre y lado: FALTA-13 |
| Nodo sin señal con «n ventanas en la memoria» y RSSI último | `LecturasNodo5min.cola`, `InterrupcionesEnergiaRed`: OK |
| Interrupciones 7 días: corte de energía / falta de red / bajón de tensión | `InterrupcionesEnergiaRed` (clases §14.8), `EventosTension`: OK |
| Tabla RSSI por nodo: ahora, promedio mes, mínimo, ventanas < −75, sugerencia «Repotenciar» | `ResumenMensualNodo.rssi_prom/rssi_min`; `ventanas_rssi_bajo` no existe: FALTA-13 |
| «Informe para TI» (PDF) | `ResumenMensualNodo` + endpoint (S4): OK |
| Ficha del nodo: firmware, errores Modbus, reinicios y causa, paquetes; «Programar nodo» | `Nodos.firmware_version` (V012), `causa_reinicio`, `modbus_errores`; programación: FALTA-17 |
| Admin › Cierres mensuales: Compilar totales → Archivo por línea (SHA-256) → Copias (Drive, correo 1, correo 2, USB) → Restauración de prueba → Purga bloqueada; «Registrar copia en correo 2/USB», «Purgar (bloqueado)» | `CompilacionesMensuales`, `ArchivosMensuales`, `CopiasArchivoMensual`, `sp_vx_compilacion_mensual`, `sp_vx_copia_archivo_registrar`, `sp_vx_purga_ejecutar`: OK |
| Admin › Espacio: barra por tabla (GB), aviso 80 % / meta 50 %, tabla de copias por mes y restauración | `sp_vx_espacio_obtener`, `CopiasArchivoMensual.huella_ok`: OK |
| Admin › Modelos: alta de modelo (marca, modelo, protocolo, velocidad·paridad, copiar mapa de) y mapa (variable, registro, registro alto, tipo, escala, confirmado) | `ModelosInversor`, `MapaRegistrosInversor`, `sp_vx_modelo_inversor_guardar`, `sp_vx_mapa_registros_guardar`: OK |
| Admin › Usuarios: crear usuario (rol base, enlace de activación) | `Usuarios` y `sp_vx_actor_admin_verificar` existentes: OK |
| Admin › Roles: matriz usuario × pestaña (no / ver / editar) + presets + columna Pesos | no hay tabla de permisos por pestaña ni los roles TECNICO, DIR_PRODUCCION, AUDITOR: FALTA-9 |
| Admin › Registros: fecha, quién, área, qué cambió; áreas Usuarios, Umbrales, Lugares, Tomas, Roles, Calendario, Cierres, Producción, Modelos | `AuditoriaAcciones` (V014): OK; códigos de área nuevos por migración: FALTA-10 |

### 1.9 Lista de FALTA con propuesta mínima y migración

| N.º | Falta en F05 | Propuesta mínima | Migración |
|---|---|---|---|
| 1 | Lugares y ubicación manual (Banco 1/2, Disponibles, mover equipo, `vw_EquipoLugarVigente`) | Adoptar los nombres del C3: `ZonasPlanta` → `Lugares` (+ `padre_lugar_id`, catálogo `TIPO_LUGAR`), `UbicacionesEquipo` → `UbicacionesActivo` (tipo de activo + id, para CERO, nodo, caja, componente según F07 «A»); sembrar Cúcuta › Líneas › Línea n › Fuera de línea › Banco 1, Banco 2, Disponibles; **el minado llena** la ubicación MANUAL de los CEROS sin toma; vista `vw_EquipoLugarVigente` (toma vigente > manual/baliza); `sp_vx_lugar_guardar`, `sp_vx_equipo_mover` | V024 (y `lugar_zona_id` de V025). Cambia «tablas vacías» del dic. §0 y línea 530 de migraciones |
| 2 | Edición del programa confirmado con reautenticación y bitácora | Tabla `ProgramaMensualHistorial` (programa, fecha, usuario, motivo, antes/después, hash); `sp_vx_programa_modificar` (exige usuario, clave y motivo); el trigger `TR_ProdLotes_plan_inmutable` solo deja pasar ese procedimiento y solo en lotes sin cierre; «sin nueva carga para ese mes» se mantiene | V026 |
| 3 | Variables de «Pegar programa» | `ProgramasMensuales`: `fecha_lanzamiento DATE`, `turnos_dia TINYINT`, `horas_turno TINYINT`, `rendimiento_pct DECIMAL(5,2)` (NULL) | V026 |
| 4 | Código visible del lote `L1-2612-03` | `ProduccionLotes.codigo` pasa a `L{línea}-{aamm}-{nn}` (consecutivo por línea y mes, UQ) en lugar de `LT-00001` | V026 |
| 5 | Atributos de producto: espesor, esmalte g/m², absorción | `ProduccionProductos`: `espesor_mm`, `esmalte_g_m2`, `absorcion` (NULL, editables) | V026 |
| 6 | m² por calidad en lotes en curso incluye tercera | `ProduccionTramoM2.m2_tercera DECIMAL(12,2) NULL` | V026 |
| 7 | kWh de un CERO por línea en un mes cerrado | `ResumenMensualEquipo`: agregar `linea_id` a la clave (o tabla `ResumenMensualEquipoLinea`) | V027 |
| 8 | `vw_CostoOportunidad` | Vista: `Paros` con `detiene_linea = 1` × `piezas_min` × `area_m2` × `PreciosProducto` vigente a la fecha del paro (supuesto: calidad PRIMERA), por línea y mes; sin precio vigente no se estima | V028 |
| 9 | Permisos por pestaña y roles del C3 | Tabla `PermisosPestana` (usuario, pestaña, no/ver/editar); sembrar los roles que faltan (`TECNICO`, `DIR_PRODUCCION`, `AUDITOR`; `CONSULTA`, `ING_MANTENIMIENTO`, `ADMINISTRADOR` ya existen en el backend); `CONTABILIDAD` ya está en V028 | V028 (donde ya se tocan Roles/Permisos) |
| 10 | Áreas nuevas en el Registro de cambios (Lugares, Tomas, Umbrales, Calendario, Modelos, Roles…) | Códigos de acción por migración en `AuditoriaAcciones`; no es esquema nuevo | cada migración que crea el procedimiento |
| 11 | Causas y estado «resuelto» de todos los casos de Bandeja | Ampliar `CausasParo` (ATASCAMIENTO_BOMBA, SIN_CONEXION, BAJON_TENSION, SIN_SENAL_WIFI, FALTA_ESMALTE, CAMBIO_FORMATO, LIMPIEZA_PROGRAMADA, PRUEBA_PENDIENTE, OTRA; «Falla del inversor» se mapea a FALLA_MECANICA/ELECTRICA); `causa_id` + `resuelto_por/en` en `InterrupcionesEnergiaRed`, `EventosTension`, `SesionesMarcha`; vista `vw_Bandeja` (unión de los 7 tipos, pendiente/resuelto) | V021, V022, V023 |
| 12 | Batería del prototipo L1-C01 | Mantener `NIVEL_BATERIA` habilitada **solo para `Nodos.tipo = PILOTO`**; `LecturasNodo5min.bateria_pct TINYINT NULL`; conservar `BATERIA_AVISO_PCT = 30` además de `BALIZA_PILA_AVISO_PCT` (corrige dic. §14.11 y variables §5) | V019/V020 |
| 13 | Puntos de acceso y constantes de señal | Tabla `PuntosAcceso` (nombre AP-1/AP-2, `bssid`, `lado_valor_id`); `ResumenMensualNodo.ventanas_rssi_bajo`; parámetros `RSSI_DEBIL_DBM = -75`, `RSSI_META_DBM = -67` | V017/V019/V027 |
| 14 | Placas de los motores | Sembrar `Motores` con Cemer IE1-MSE90S-4 (bomba; 60 Hz 1,32 kW, 4,3/2,5 A, 275/480 V) y Techtop T713-4 (agitador; 0,55 kW, 2,71/1,57 A, 220/380 V) con `placa_verificada = 1`; agregar `conexion` (Δ/Y) y guardar el régimen de 50 Hz en columnas o JSON corto (la placa trae dos regímenes) | V018 |
| 15 | Sonda DS18B20 como repuesto/componente (aparece como `DS-18` en Repuestos del C3) | Semilla: `TiposComponente` y `Repuestos` con `SONDA_DS18B20` | V025 |
| 16 | `sp_vx_calendario_lineas_guardar` (parte periodos, sin solapes) | Procedimiento nuevo | V023 |
| 17 | «Programar nodo» (parámetros del ESP32) | `ParametrosHistorial.ambito` admite `NODO`; la OTA queda en S12 | V019 |
| 24 | Precios: tres calidades e IVA | Pantalla S9a: tres filas PRIMERA/SEGUNDA/TERCERA por producto × formato y rótulo «sin IVA · IVA 19 %» (`IVA_PCT`) | sin esquema |
| 25 | «Crear revisión» trae prioridad | `IntervencionesMantenimiento.prioridad` (NORMAL/ALTA) | V025 |
| 26 | Recorrido de la orden: «llega al banco» | `IntervencionesMantenimiento.llegada_lugar_en DATETIME2(0) NULL` | V025 |
| 30 | «Confirmar revisión» sin orden | `sp_vx_revision_confirmar` (apaga `revisar_antes_uso` con auditoría) | V025 |
| 31 | Ciclo de mantenimiento (días SAP, horas, ciclos I/II/III) | Vista `vw_CicloEquipo` (desde la última orden con `reinicia_ciclo = 1`) | V025 |

### 1.10 [DUDA] que los documentos no permiten decidir

| N.º | Duda |
|---|---|
| DUDA-1 | **Tendencia de un mes purgado.** El C3 dice «la tendencia sale del archivo del mes». Tras la purga el detalle solo está en Drive/correos/USB; `GraficasMensuales` es una gráfica por línea y mes, no por CERO ni por variable; y `ResumenMedicionHora` ya no se guarda (decidido). Falta decir si el backend descarga el archivo de Drive (solo la copia DRIVE puede ser asistida), si se conserva una gráfica por CERO y variable, o si el Dashboard de un mes cerrado muestra solo estados y totales |
| DUDA-2 | **Alcance del lente de mes cerrado.** El C3 solo muestra el selector con la pestaña Administración activa y lo reinicia a «En vivo» al salir; sin embargo cada pestaña tiene su banner «Mes cerrado…». No queda claro qué pantallas se pueden ver en un mes cerrado (P13/O12/S10) |
| DUDA-3 | **Plan por horas.** El C3 usa 1.500 h y «≈ 20–30 días de marcha en 90 días»; F05/charter usan `HORAS_CICLO_OBJETIVO` = 2.160 h (PROVISIONAL). Se toma el valor de `PlanesMantenimiento`/parámetro; cuál valor inicial va en la semilla lo decide el usuario |
| DUDA-4 | **Pantallas de configuración que el C3 no dibuja.** El C3 no tiene pantallas para plantas, líneas, tramos, tipos de equipo, funciones, perfiles, umbrales, parámetros por ámbito ni catálogos (aunque el Registro lista áreas «Umbrales» y «Tomas»). Sin ellas O9 y S6 no se pueden cumplir como están escritas; hay que dibujarlas (boceto nuevo, p. ej. subpestañas de Administración) o aceptar que se entreguen sin boceto |

---

## 2. Lo que F05 tiene y ninguna pestaña del C3 usa

| Elemento de F05 | ¿Sobra o es interno? |
|---|---|
| `LecturasInversorExtra`, `MapaRegistrosInversor.columna_lectura NULL` | Interno (GA500 no lo necesita); queda para otras marcas |
| `LecturasNodo5min`: `canal`, `heap_libre_kb`, `t_nodo_c`, `latencia_ms`, `v_alim_mv` (`bssid` sí se usa con FALTA-13) | Diagnóstico de TI / hardware; internos |
| `EventosInversor.motivo_valor_id` (`VISCOSIDAD`, `GRAMAJE`, …) | Sin pantalla; sobra por ahora o se agrega al caso de Bandeja «cambio de frecuencia» |
| `Paros.desenlace_defecto` (A/B/C), `puntaje_firma`, `causa_sugerida` (el C3 guarda `firma .82` pero no la dibuja) | Internos; la causa sugerida sí se muestra |
| `Equipos.tiene_postdata`, componente `POSTDATA` | Sin pantalla |
| `Balizas`, `AsignacionBalizaEquipo`, `EventosPostura`, `ZonasPlanta.x_m/y_m/ancho/alto` | Hardware pendiente (S13); el C3 solo dibuja la baliza como pieza |
| `TramosLinea`, `MOTOR_TRAMO_CORREA`, `FuncionesMotor.TRACCION_CORREA` | S15 (futuro); no se dibuja |
| `MedidoresEnergia`, `LecturasMedidorEnergia` (cobertura, S9b) | Sin pantalla en el C3 |
| `CostosUnitarios` (`HORA_TECNICO`, `HORA_LINEA_PARADA`), `PreciosRepuesto`, costo por m² y por paro (S9a) | Sin pantalla; el C3 dice «sin costos de las órdenes en esta vista» |
| `ProduccionLotes.m2_stock`, `umbral_pct`, `m2_esperados`, `duracion_estimada_h` y la fecha tentativa (S7) | El C3 solo muestra «m² meta» (`m2_programados`); decidir si se agregan columnas a la tabla del programa |
| `ProduccionLoteCierre` (censado/digitado por calidad, versión) | Tabla usada, pero el C3 no tiene el formulario de cierre |
| `ResumenMensualToma` (`fallas`, `alarmas`, `bus_dc_min_v`) | Interno (insumo del cierre) |
| `ParametrosHistorial` (ámbitos), `UmbralesInversor` editables, `CatalogosValores`, `TiposEquipo`/`PerfilesEquipo` | Se leen en pantallas, pero no se editan en ninguna (DUDA-4) |
| `Plantas` (multiplanta), `Areas` con totalizador | El C3 es una sola planta «Cúcuta» |
| `SesionesMarcha` (totales, `fin_motivo`, `rol_cero`) | Interno; solo el caso «huérfana» |
| `CompilacionesMensuales.parametros_json/hash`, `EjecucionesMantenimiento` | Internos |
| `GraficasMensuales.svg_comprimido` | Se usa en el historial del mes, que el C3 no dibuja explícitamente (DUDA-1/2) |
| `ResumenMedicionHora` | Paso intermedio de la gráfica mensual (decidido); se borra con la purga |

---

## 3. Propuestas P1–P13 del charter §14 frente a las pestañas del C3

Decisión de F05 `ESTADO.md`: las pantallas del C3 reemplazan las propuestas de §14.

| # | Propuesta | Pestaña del C3 que la reemplaza | Estado |
|---|---|---|---|
| P1 | Consola de configuración | Administración › Modelos, Usuarios, Roles, Registros; Planta (caja: cambiar nodo, + toma, trasladar sonda; Lugares: + Lugar, Mover); Producción › Calendario; Energía › Precios | **Parcial**; plantas, líneas, tramos, tipos, perfiles, umbrales, parámetros y catálogos no están dibujados (DUDA-4) |
| P2 | Ficha del equipo | Equipos (4 subpestañas) + ficha lateral + Dashboard | Reemplazada; motor de tramo no (S15) |
| P3 | Bandeja de paros propuestos | Bandeja › Por revisar / Resueltos | Reemplazada; falta «Descartar» |
| P4 | Horas reales frente a SAP | Mantenimiento › Ciclo: SAP y horas; dona de ciclos del Dashboard; dona en Equipos | Reemplazada |
| P5 | Producción: carga con vista previa y cierre de lote | Producción › Pegar programa, Programa del mes, Lotes y cierre | Reemplazada; falta formulario de cierre |
| P6 | «Energía y red» para TI | Red y nodos (topología, interrupciones 7 d, tabla RSSI, Informe para TI) + casos de Bandeja | Reemplazada (no confundir con el «P6» de F02b) |
| P7 | Calendario de líneas en Distribución | Producción › Calendario (no en Planta) | Reemplazada, cambia de pestaña |
| P8 | Cierre mensual | Administración › Cierres mensuales y Espacio | Reemplazada |
| P9 | Gráficas comparables (2–4+) y exportables | Dashboard muestra **una** variable a la vez (7 botones, T1/T2); sin exportar | **Desaparece** como pantalla (queda como mejora futura) |
| P10 | Mapa de planta con ubicación estimada | Planta › Lugares y Dashboard «Ubicación de equipos» | Reemplazada solo en ubicación manual/por toma; la zona estimada por baliza queda en S13 |
| P11 | Filtro por acción en el Registro de cambios | Administración › Registros (filtro por **área**) | Reducida a filtro por área |
| P12 | Conservar filtros al cambiar de pantalla | Comportamiento: el estado `S` conserva filtros durante la sesión | Sin pantalla; criterio de prueba |
| P13 | Historial del mes | Lente «archivo» de la cabecera + banners «Mes cerrado» | Parcial (DUDA-2) |

Tampoco están en el C3: «sesiones huérfanas en Distribución» (sale como caso de Bandeja y fila de la vista de línea), «avisos de 24 h Con señal / Sin señal» (solo el punto de estado de los árboles) y «Distribución con puntos anómalos» (S10).

---

## 4. Ajustes concretos a los sprints

| Sprint | Ajuste para que construya exactamente el C3 |
|---|---|
| S0 | Sin cambio. Añadir a la búsqueda de «1..6» el selector `[1,2,3,4,5,6]` del Programa y `LINEAS` del boceto como lo que no se debe copiar |
| S1 | Línea 288: quitar «resumen por hora en base» de las preguntas abiertas (cerrada). Agregar al repaso las 31 diferencias de §1.9 y las 4 dudas de §1.10 |
| S2 | Aplicar FALTA-1…17, 25, 26, 30, 31 en V017–V028 (no se agregan migraciones: caben en las existentes). La purga borra `ResumenMedicionHora` siempre (sin parámetro). `sp_vx_calendario_lineas_guardar`, `sp_vx_lugar_guardar`, `sp_vx_equipo_mover`, `sp_vx_programa_modificar`, `sp_vx_revision_confirmar`, `vw_Bandeja`, `vw_CostoOportunidad`, `vw_CicloEquipo` y `vw_EquipoLugarVigente` entran al listado de procedimientos «que el minado y el cierre llaman» |
| S3/S5 | El minado llena la ubicación MANUAL de los CEROS fuera de línea y los lugares; el calendario de líneas con rotación (L3/L5 apagadas ahora; L2/L4 hace 15 días) |
| S4 «señal y sesiones» | Pasa a construir **Red y nodos** completa (topología con puntos de acceso, interrupciones 7 d, tabla RSSI, Informe para TI), los casos de red/corte/tensión/huérfana de Bandeja, la leyenda «Señales» de Planta, la variable RSSI y la leyenda «Sin señal» del Dashboard, y el anillo/barra de batería. Quitar «desplegable en Distribución» y «avisos de 24 h» (el C3 no los dibuja) salvo que el usuario los pida |
| S6 «configuración» | Alcance C3: Planta (caja, toma, nodo, sonda, Lugares + Mover), Administración › Modelos/Usuarios/Roles (matriz por pestaña)/Registros (filtro por área), alta de tipos y perfiles solo si DUDA-4 se resuelve con boceto. **Calendario de líneas sale de S6 y pasa a S7.** P11 pasa a filtro por área. Quitar de «Terminado» lo de la «línea 7 de prueba» si choca con «no existe línea 7»: usar una planta de prueba con otro código |
| S7 «producción» | Pantallas: Flujo (con tercera), Calendario, Lotes y cierre, Pegar programa (con las 5 variables), Programa del mes con edición reautenticada y bitácora (FALTA-2). Agregar al C3 el formulario de **cierre de lote** (censado/digitado por calidad, versión) antes de construir. Quitar de las tareas «m² para stock, umbral %, m² esperados, fecha tentativa y duración» como columnas visibles, o añadirlas al boceto. La prueba «0 recargas aceptadas» se mantiene; la edición con registro se prueba aparte. Incluir **Energía › Flujo de energía** (por mes y por lote) aquí o en S9a |
| S8 «mantenimiento» | Pantallas: Bandeja (Por revisar, Resueltos, Pareto) con «Anotar causa», «Crear revisión» (con prioridad), «Mover»; Mantenimiento (Ciclo, Órdenes en 4 columnas, Repuestos, recorrido de la orden); Equipos (4 subpestañas, vida 30 d, «Confirmar revisión»). Agregar «Descartar» al C3. **MTBF/MTTR no están en el C3**: dejar las vistas y pruebas O4/O5 pero sin pantalla hasta que se dibuje, o dibujar. Las 2–3 advertencias minadas se prueban en Bandeja (no en «Cambios de estado») |
| S9a | Pantallas: Energía › Precios (ficha del producto, 3 calidades, kWh, IVA, gráfica de vigencias) y Costo de oportunidad (`vw_CostoOportunidad`). «Informe mensual de costo por m², mano de obra y repuestos» no está en el C3: o se dibuja o se difiere. El precio de pérdida usa calidad PRIMERA salvo otra decisión |
| S9b | Sin pantalla en el C3 (cobertura y lecturas de contadores): queda fuera de la ruta y sin boceto |
| S10 «gráficas» | Reducir a: Dashboard (7 variables, T1/T2, Resumen/Detalle, ciclos, tabla) y Distribución de Planta. Quitar «2–4+ variables comparables», «exportar CSV/SVG» y «puntos anómalos en Distribución» (no están en el C3) o dibujarlos. «Historial del mes»: queda condicionado a DUDA-1 y DUDA-2 |
| S11 | Además del volcado: confirmar que no queda `RESUMEN_HORA_EN_BASE` en semillas ni procedimientos |
| §14 y §13 del charter | Reescribir §14 como «mapa P→pestaña» (tabla de §3) y la línea 562 («las mejoras son propuestas») para decir que las pantallas aprobadas son las del C3 |

---

## 5. Lugares que mencionan `RESUMEN_HORA_EN_BASE` o «resumen por hora en la base» y hay que corregir

Ruta base: `docs/modelo_de_datos_y_plan_del_proyecto/`. La decisión cerrada: `ResumenMedicionHora` es paso intermedio de la gráfica mensual, no se guarda en la base y `RESUMEN_HORA_EN_BASE` se retira.

| Archivo:línea | Qué dice | Corrección |
|---|---|---|
| `F05_basedatos_diccionario_y_migraciones/diccionario_de_datos.md:429` | «Por defecto solo en el archivo de la nube, no en la base (pregunta abierta)» | Quitar «por defecto» y «pregunta abierta»: paso intermedio, se borra con la purga |
| `F05_.../diccionario_de_datos.md:811` | Fila `RESUMEN_HORA_EN_BASE` = 0 | Eliminar la fila del parámetro |
| `F05_.../diccionario_de_datos.md:641` | `tablas_incluidas` lista `ResumenMedicionHora` | Revisar: puede quedar dentro del archivo como insumo de la gráfica, aclarar que no es dato fiel |
| `F05_.../migraciones_en_papel.md:710` | Purga: «`ResumenMedicionHora` (si `RESUMEN_HORA_EN_BASE = 0`)» | Borrar siempre, sin condición |
| `F05_.../migraciones_en_papel.md:713` | Semilla `RESUMEN_HORA_EN_BASE = 0` | Quitar de la semilla de V019/V027 |
| `F05_.../migraciones_en_papel.md:698` | El servicio de archivo exporta `ResumenMedicionHora` | Aclarar «paso intermedio, solo para dibujar la gráfica» |
| `F05_.../migraciones_en_papel.md:829` | Fila de volumen «ResumenMedicionHora y `Mediciones`…» | Revisar (la tabla es transitoria) |
| `F05_.../migraciones_en_papel.md:852` | «10 años, si `ResumenMedicionHora`/resumen por hora se queda en la base» | Eliminar la variante |
| `F05_.../migraciones_en_papel.md:854` | «10 años, segunda planta y resumen por hora en la base ≈ 5,8 GB (58 %)» | Eliminar la variante |
| `F05_.../migraciones_en_papel.md:856` | «conviene dejar el resumen por hora solo en el archivo» | Reescribir como regla, no como consejo |
| `F05_.../ESTADO.md:177` | «con resumen por hora ≈ 5,8 GB (58 %)» | Quitar la variante |
| `F05_.../ESTADO.md:114-116` | Ya dice «se retira» | Dejar; revisar que diga «se borra con la purga» sin «va dentro del archivo» como dato fiel |
| `F06_gestion_charter_y_sprints/charter_del_proyecto.md:162` | «segunda planta y resumen por hora en la base ≈ 5,8 GB» | Quitar la variante |
| `F06_.../charter_del_proyecto.md:288` | S1: «preguntas abiertas (resumen por hora en base, …)» | Quitar ese punto |
| `F06_.../ESTADO.md:60` | «5,8 GB (58 %) si además el resumen por hora queda en la base» | Quitar la variante |
| `../fases/F07_implementacion/ESTADO.md:40` | Paso 3 lista «resumen por hora en base» entre las preguntas por responder | Marcar como cerrada (la línea 30 ya está bien) |

Código vivo que aún usa la tabla (no es documento): `database/migrations/V016__retencion_espacio.sql`, `database/procedures/R__sp_vx_compilacion_mensual.sql`, `R__sp_vx_compilacion_datos.sql`, `R__sp_vx_purga_ejecutar.sql`. Solo se tocan en S2.
