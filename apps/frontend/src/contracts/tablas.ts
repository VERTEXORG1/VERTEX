/**
 * Contrato de Administración › Tablas de las pantallas, tanda 2b (fijado por el orquestador, 10/12/2026). El backend lo copia tal cual.
 * Boceto: BOCETO_C3/boceto_C3_aprobado.html — TAB_SEC (2111–2142: 8 sectores), tabT (2143), configAdmin (2245–2256),
 * ParametrosHistorial (2228–2229, «Ámbito» + «Parámetros vigentes»).
 * 2b = SOLO LECTURA de todas las tablas + «+ Agregar vigencia» en ParametrosHistorial (así PORCENTAJE_EVENTO es editable).
 * Editar/Agregar en las demás tablas queda para otra tanda: el botón se muestra deshabilitado con title «Tanda siguiente».
 * Todo solo ADMINISTRADOR (401 sin sesión, 403 sin rol).
 *
 * GET /api/admin/tablas → RespuestaCatalogoTablas
 *   Sectores y tablas = TAB_SEC del boceto, copiado literal del boceto (sectores, tabla, qué guarda, edición,
 *   vacía) en el backend como lista blanca `tablas.catalogo.ts` (60 tablas; todas existen en VERTEX_PRUEBA).
 *   filas = conteo aproximado de sys.partitions (index_id IN (0,1)).
 *
 * GET /api/admin/tablas/:tabla?limite=200 → RespuestaTabla
 *   :tabla debe estar en la lista blanca (si no, 404). Columnas de INFORMATION_SCHEMA.COLUMNS en su orden, EXCEPTO las
 *   sensibles: nombre que contenga hash, password, contrasena, token, secret, salt (no se envían jamás). SELECT TOP (limite ≤ 500)
 *   ordenado por la clave primaria DESC (si no hay, por la 1.ª columna). Valores: fechas ISO UTC, binarios → «(binario)»,
 *   uniqueidentifier → texto. Nombre de tabla y columnas siempre con QUOTENAME, nunca concatenados desde la petición.
 *
 * GET /api/admin/parametros?ambito=&ambitoId=&todos=0 → RespuestaParametros
 *   ParametrosHistorial: por defecto solo vigentes (vigente_hasta IS NULL); todos=1 trae el historial. Filtro por ámbito opcional.
 *   Orden: clave, ambito, ambito_id, vigente_desde DESC.
 *
 * POST /api/admin/parametros → RespuestaParametros (vigentes, tras guardar)
 *   Cuerpo NuevaVigencia. Llama sistema.guardar_parametro (@clave, @ambito, @ambito_id NULL si GLOBAL, @valor, @motivo,
 *   @usuario_id = sesión, @vigente_desde (NULL → ahora), @ip_origen, @sin_auditoria = 0). La fila nueva cierra la vigente.
 *   THROW 50400 → 400, 50403 → 403, 50404 → 404, con { error } = mensaje del SP.
 */

export type Edicion = 'VAE' | 'VA' | 'H' | 'V'; // ver·agregar·editar | ver·agregar | historial (solo se agrega) | solo ver

export interface TablaCatalogo {
  tabla: string;
  queGuarda: string;     // texto del boceto
  edicion: Edicion;
  vaciaPermitida: boolean;
  filas: number | null;  // null si no se pudo contar
  conEditor: boolean;    // tanda 2c: Agregar/Editar habilitados
}

export interface SectorTablas {
  codigo: string;        // ele, mec, pro, ene, pla, red, usr, par
  nombre: string;        // Eléctrico, Mecánico y mantenimiento, …
  tablas: TablaCatalogo[];
}

export interface RespuestaCatalogoTablas { sectores: SectorTablas[]; }

export interface ColumnaTabla { nombre: string; tipo: string; nula: boolean; esClave: boolean; }

export interface RespuestaTabla {
  tabla: string;
  columnas: ColumnaTabla[];
  filas: (string | number | boolean | null)[][]; // en el orden de `columnas`
  total: number | null;  // conteo de sys.partitions
  limite: number;
}

export const AMBITOS = ['GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'NODO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE'] as const;
export type Ambito = (typeof AMBITOS)[number];

export interface ParametroFila {
  id: number;            // param_hist_id
  clave: string;
  valor: string;
  ambito: string;
  /** v2: número del ámbito en texto (planta_num, sistema_id, equipo_num, inversor_num, modelo_inversor_id, variable_num, caja_num) */
  ambitoId: string | null;
  vigenteDesde: string;  // ISO UTC
  vigenteHasta: string | null;
  motivo: string | null;
  cambiadoPor: string | null; // username si se puede unir con Usuarios, si no null
}

export interface RespuestaParametros { filas: ParametroFila[]; }

export interface NuevaVigencia {
  clave: string;
  ambito: Ambito;
  ambitoId: string | null;
  valor: string;
  vigenteDesde: string | null; // ISO UTC; el formulario manda el día de Colombia a las 05:00Z
  motivo: string;
}

/* ───────────────────────── Tanda 2c (11/12/2026): edición por tabla ─────────────────────────
 * 2c-1 = sector Energía: MedidoresEnergia (VAE), LecturasMedidorEnergia, TarifasEnergia, CostosUnitarios,
 * PreciosProducto, PreciosRepuesto (H). Las demás tablas siguen con Editar/Agregar deshabilitados «Tanda siguiente».
 * Boceto: configAdmin (2245–2256) — botones «+ Agregar» («+ Agregar vigencia» en H) y «Editar» (deshabilitado en H con
 * title «Historial inmutable: solo se agrega; la fila nueva cierra la vigente»), UN input «Motivo del cambio» y «Guardar»
 * para toda la tabla; tabT (2143): Editar abre las celdas salvo la 1.ª columna (clave), Agregar pone una fila vacía arriba;
 * PreciosProducto usa preciosCalidadPlano (1801–1807): producto·formato × calidad, $/m² sin IVA editable, «Con IVA» =
 * precio × (1 + IVA_PCT/100) calculado, desde/hasta, «Guardar vigencias».
 *
 * Catálogo: TablaCatalogo gana `conEditor` (true solo en tablas con editor en esta tanda o anteriores: ParametrosHistorial
 * y las 6 de Energía).
 *
 * GET /api/admin/tablas/:tabla/formulario → FormularioTabla (404 si la tabla no tiene editor)
 *   Opciones de las listas leídas de la base: medidores activos, plantas, líneas (L<numero>), áreas, repuestos,
 *   catálogos CONCEPTO_COSTO, FRANJA_TARIFA y CALIDAD_PRODUCTO (activos). `filasEditables` solo en VAE (≤ 500).
 *   En PreciosProducto trae además `precios` (matriz) e `ivaPct` (parámetro IVA_PCT vigente, GLOBAL).
 *
 * POST /api/admin/tablas/:tabla/filas  { filas: ValoresFila[], motivo } → RespuestaGuardado
 *   Agrega (VAE: alta; H: vigencia nueva, el SP cierra la vigente). Varias filas = una sola transacción: si una falla,
 *   no se guarda ninguna y el error dice el número de fila (1..n).
 * PUT  /api/admin/tablas/:tabla/filas/:id { valores: ValoresFila, motivo } → RespuestaGuardado (solo VAE)
 *
 * Guardar = el SP de la tabla con @actor_id = sesión y @ip_origen; el SP verifica ADMINISTRADOR, exige motivo ≥ 10
 * caracteres y audita (seguridad.auditar). THROW 50400 → 400, 50403 → 403, 50404 → 404, 50409 → 409, { error } = mensaje
 * del SP. Validación previa en el backend: tabla con editor, campos conocidos, obligatorios presentes, tipos.
 *   MedidoresEnergia        (medidor: sin procedimiento)         (@medidor_id = :id en PUT)
 *   LecturasMedidorEnergia  energia.registrar_lectura_medidor
 *   TarifasEnergia          energia.guardar_tarifa_energia
 *   CostosUnitarios         energia.guardar_costo_unitario    (valor único o rango mín–máx)
 *   PreciosProducto         produccion.guardar_precio_producto   (TERCERA desactivada por V044: el SP la rechaza)
 *   PreciosRepuesto         mantenimiento.guardar_precio_repuesto
 * Fechas DATE como 'AAAA-MM-DD' (día de Colombia), sin hora.
 *
 * 2c-2 = sector Planta (Plantas, Areas, Lineas, TramosLinea, CajasInversores, Lugares: VAE; UbicacionesActivo: H).
 *   Estos SP se identifican por códigos, no por id: en PUT el backend lee la fila por :id y toma de ella los campos `clave`
 *   (los que vengan en el cuerpo se ignoran). En edición, NULL en un SP = «sin cambio».
 *   Plantas planta.guardar_planta · Areas planta.guardar_seccion · Lineas planta.guardar_linea · TramosLinea planta.guardar_tramo ·
 *   CajasInversores red.guardar_caja (también fija el número de puntos activos) · Lugares planta.guardar_ubicacion (@lugar_id) ·
 *   UbicacionesActivo planta.mover_equipo (el motivo va en @nota). Puntos queda sin editor: no hay SP por punto (se cuentan en la caja).
 *
 * 2c-3 = sector Red (11/12/2026).
 *   Nodos (VAE, :id = nodo_id GUID, clave mac) red.editar_nodo: mac (clave), nombre, tipo (CAJA|PILOTO|RECEPTOR_BANCO),
 *     fecha_instalacion (vacío = hoy al registrar), intervalo_envio_min (1–1440; vacío = parámetro INTERVALO_REGISTRO_MIN),
 *     dispositivo_codigo (lista: Dispositivos NODO activos sin nodo + el del propio nodo; vacío = 'NODO-<MAC>' al registrar,
 *     al editar conserva), lugar_id (vacío en Editar = quitar el lugar → el backend manda -1). firmware_version no se edita
 *     (la informa el ESP32). Ni la lista ni las filas leen Dispositivos.clave_hash.
 *   Dispositivos: SIN editor. No hay SP que lo edite: el dispositivo NODO nace al registrar el nodo y la clave no se toca desde
 *     Tablas (nunca se muestra ni se devuelve).
 *   AsignacionNodoCaja (H): una fila nueva = asignar o retirar. Campos mac (nodos que no son RECEPTOR_BANCO), caja_codigo (cajas
 *     activas; vacío = retirar el nodo de su caja) y confirmar_traslado (sí/no, por defecto no). Caja indicada →
 *     red.asignar_nodo_caja (cierra la vigente del nodo y de la caja; 409 TRASLADO_/REEMPLAZO_REQUIERE_CONFIRMACION hasta marcar
 *     confirmar_traslado); caja vacía → retiro de nodo (eliminado). Hora = ahora UTC.
 *   PuntosAcceso (VAE, :id = ap_id, clave planta_codigo + nombre) red.guardar_punto_acceso: planta_codigo y nombre (clave), bssid
 *     (12 hex, con o sin «:»/«-»), lado_codigo (LADO_PLANTA), referencia, activo. NULL = sin cambio (bssid y referencia no se vacían).
 *
 * 2c-4 = sector Parámetros y catálogos (11/12/2026). ParametrosHistorial ya tenía editor (tanda 2); los espejos (V) y
 *   GraficasGuardadas siguen en solo lectura; Variables queda sin editor (no hay SP: SP nuevo, agente 09, «sí» aparte).
 *   Los tres SP se identifican por código (porFila, NULL = sin cambio):
 *   CatalogosValores (:id = valor_id) sistema.guardar_catalogo_valor: catalogo y codigo (clave; catalogo = lista de los existentes,
 *     en Agregar se puede escribir uno nuevo: tipo texto), nombre (obligatorio), orden (vacío = el siguiente), activo.
 *   TiposEquipo (:id = tipo_equipo_id GUID) planta.guardar_tipo_equipo: codigo (clave), nombre, descripcion, es_movil, usa_roles,
 *     prefijo_codigo, activo.
 *   PerfilesEquipo (:id = perfil_id GUID) planta.guardar_perfil_equipo: codigo (clave), tipo_equipo_codigo (clave: no cambia
 *     después de crearse), nombre, descripcion, motores_esperados, sondas_esperadas, tomas_esperadas, funciones (texto: códigos
 *     de FuncionesMotor separados por coma; si se envía REEMPLAZA las del perfil), activo.
 *
 * 2c-5 = sector Eléctrico (11/12/2026). Las 11 tablas con editor. «modelo de inversor» en listas = valor 'marca|modelo' (el backend
 *   lo parte en @marca y @modelo). Vacío en una lista de H con «retirar» = cierra la vigencia sin abrir otra.
 *   Motores (VAE, clave codigo) mantenimiento.guardar_motor: datos de placa (nombre, funcion_codigo, tipo_equipo_codigo, marca, modelo,
 *     fabricante, potencia_kw, rpm_nominal, tiene_reductor, corriente_nominal_a, voltaje_nominal_v, frecuencia_nominal_hz, polos,
 *     factor_potencia, eficiencia_pct, factor_servicio, placa_verificada, conexion Y|D|D_Y, corriente_nominal_alt_a,
 *     voltaje_trabajo_v, clase_eficiencia, montaje, grado_ip, clase_aislamiento, servicio, rodamiento_de, rodamiento_nde, peso_kg,
 *     fabricado, activo). Sin montaje (va en EquipoMotorHistorial) ni regimen_alterno_json.
 *   FuncionesMotor (VAE, clave tipo_equipo_codigo + codigo) mantenimiento.guardar_funcion_motor: nombre, activo.
 *   ModelosInversor (VAE, clave marca + modelo) red.guardar_modelo_inversor: protocolo MODBUS_RTU|MODBUS_TCP|OTRO,
 *     funciones_modbus, baudios, paridad N|E|O, notas, activo.
 *   MapaRegistrosInversor (H) red.guardar_mapa_registros: modelo, variable_codigo, registro, registro_alto,
 *     tipo_dato UINT16|INT16|UINT32|BITS, escala, columna_lectura, confirmado (cierra la fila vigente del modelo × variable).
 *   CodigosFallaInversor (VAE, clave modelo + sigla) red.guardar_codigo_falla: descripcion, grupo (SOBRECORRIENTE|TENSION|
 *     TERMICA|SOBRECARGA|COMUNICACION|OTRA), es_alarma, valor_registro.
 *   Inversores (VAE, clave serie) red.registrar_inversor (registra o edita): marca, modelo (nombre del modelo), corriente_nominal_ca,
 *     corriente_motor_programada_ca, direccion_modbus 1–247, potencia_kw, firmware, motor_codigo (motor de tramo; vacío = desligar).
 *   [11/12, V045] red.guardar_umbral_inversor recibe @actor_id como los demás; red.registrar_sonda recibe @motivo;
 *   Sondas › Editar: alias → red.editar_sonda, «Dar de baja» → red.dar_de_baja_sonda. Listas de variables: «codigo · nombre».
 *   UmbralesInversor (H) red.guardar_umbral_inversor: ambito MODELO|INVERSOR, variable_codigo,
 *     modelo_inversor_id o inversor_id según el ámbito, umbral_min, umbral_max, habilitado, umbral_paro, histeresis.
 *   Sondas (VAE, :id = sonda_id, clave rom) Agregar = red.registrar_sonda (rom 16 hex, alias; ese SP no recibe motivo: el motivo
 *     se pide igual y no viaja); Editar = solo «Dar de baja» → red.dar_de_baja_sonda (la fila nunca se borra).
 *   TomaInversorHistorial (H) red.asignar_inversor_toma: serie, caja_codigo, toma_numero, cero_codigo (vacío = punto sin CERO),
 *     motor_codigo, numero_en_caja, confirmar_traslado.
 *   AsignacionSondaCero (H): rom, equipo_codigo, funcion_codigo, confirmar_traslado. Equipo indicado → red.asignar_sonda;
 *     vacío → red.desasignar_sonda.
 *   EquipoMotorHistorial (H) mantenimiento.guardar_motor solo con codigo (motor) y equipo_codigo (vacío = retirar el motor de su equipo).
 *
 * 2c-6 = sector Mecánico (11/12/2026). 11 tablas con editor; IntervencionesMantenimiento queda en solo lectura (V): las órdenes
 *   nacen y se cierran en la pestaña Mantenimiento (mantenimiento.registrar_intervencion / mantenimiento.cambiar_estado_intervencion, con autorización,
 *   personal y repuestos), no desde Tablas. Hora de las H = ahora UTC (no se pide «desde»). NULL al editar = sin cambio.
 *   F07 (11/12/2026): Personal, Repuestos, PlanesMantenimiento, CausasParo y CapacidadLineaFormato ya reciben @motivo (último
 *   parámetro): el motivo del formulario viaja al SP; la marca `sinMotivo` quedó sin uso.
 *   Equipos (VAE, :id = equipo_id GUID, clave codigo) planta.guardar_equipo: codigo (clave; vacío al agregar = el SP lo genera con
 *     el prefijo del tipo), tipo_equipo_codigo (clave: no cambia), nombre, perfil_codigo (perfiles activos «tipo · perfil»; vacío al
 *     agregar = el del SP), planta_codigo, area_codigo, linea_codigo (solo móviles), tramo_codigo (fijos: obligatorio al crear),
 *     descripcion, num_serie, fabricante, modelo, anio_fabricacion (1950–2100), tiene_postdata, activo; rol (PRINCIPAL|AUXILIAR|
 *     RESERVA) y principal_codigo solo al agregar (en Editar no viajan: el rol se cambia en EquipoRolHistorial).
 *   TiposComponente (VAE, :id = tipo_componente_id, clave codigo) mantenimiento.guardar_tipo_componente: nombre, es_serializado,
 *     tipo_equipo_codigo, perfil_codigo (vacío = aplica a todos → el backend manda '').
 *   Componentes (VAE, :id = componente_id → @componente_id en PUT, clave tipo_componente_codigo + serie) mantenimiento.guardar_componente:
 *     descripcion, estado ACTIVO|BAJA (BAJA la retira de su equipo). La instalación no se toca aquí.
 *   EquipoComponenteHistorial (H) mantenimiento.guardar_componente: componente_id (lista «tipo · serie» de piezas ACTIVO), equipo_codigo
 *     (vacío = retirar la pieza → ''). Instala desde ahora y cierra la instalación vigente de la pieza.
 *   EquipoRolHistorial (H) planta.cambiar_rol_equipo: equipo_codigo (equipos activos de tipos con usa_roles), rol PRINCIPAL|AUXILIAR|
 *     RESERVA, principal_codigo (solo AUXILIAR), linea_codigo (vacío = sin línea; la planta la pone el backend).
 *   Personal (VAE, :id = personal_id, clave codigo TEC-nn) mantenimiento.guardar_tecnico: rol (catálogo ROL_PERSONAL, obligatorio al crear),
 *     especialidad (ESPECIALIDAD), usuario_id (usuarios activos, username), activo. Sin datos personales.
 *   Repuestos (VAE, :id = repuesto_id, clave codigo) mantenimiento.guardar_repuesto: nombre, tipo_componente (código), unidad (texto: UND,
 *     M, KG…), tipo_equipo_id (lista de TiposEquipo con valor = tipo_equipo_num), perfil_id (perfiles activos), codigo_sap, activo.
 *     El precio va en PreciosRepuesto (2c-1).
 *   PlanesMantenimiento (VAE, :id = plan_id) mantenimiento.guardar_plan_mantenimiento. Agregar: perfil_id o equipo_id (exactamente uno;
 *     400 si no), base CALENDARIO|HORAS, cada_dias (CALENDARIO) o cada_horas (HORAS), vigente_desde (vacío = hoy); cierra el
 *     plan vigente del mismo dueño y base. Editar (@plan_id): solo cada_dias, cada_horas y vigente_hasta (los demás son clave).
 *   CausasParo (VAE, :id = causa_id, clave codigo) bandeja.guardar_causa_paro: nombre, grupo (PRODUCCION|CALIDAD|MANTENIMIENTO|FALLA|
 *     OPERACION|ENERGIA|PROGRAMA|PENDIENTE), planificado, es_falla, firma, activo (SIN_CLASIFICAR no se apaga: 409 del SP).
 *   Balizas (VAE, :id = baliza_id, clave mac) red.guardar_baliza: modelo, pila_tipo, pila_instalada_en (fecha), estado ACTIVA|BAJA,
 *     pila_pct (0–100), es_referencia, lugar_id (lugares activos). ultima_lectura_en no se edita (la informa la baliza).
 *   AsignacionBalizaEquipo (H) red.asignar_baliza: mac (balizas ACTIVA sin es_referencia), equipo_codigo (CEROS activos; vacío =
 *     retirar), confirmar_reemplazo (sí/no; 409 REEMPLAZO_REQUIERE_CONFIRMACION hasta marcarlo).
 *
 * 2c-7 = sector Usuarios y roles (11/12/2026). Solo Roles tiene editor.
 *   Roles (VAE, :id = rol_id GUID, clave codigo) seguridad.guardar_rol (@actor_id, @codigo, @nombre, @descripcion, @activo, @motivo,
 *     @ip_origen): codigo (clave; 3–50 A–Z, 0–9, _; el SP valida), nombre (obligatorio al crear), descripcion, activo
 *     (ADMINISTRADOR no se apaga: 400 del SP). NULL al editar = sin cambio. Con @motivo (sin `sinMotivo`).
 *   Usuarios (F07: VAE, solo editar; `sinAlta: true` → sin botón Agregar, el POST responde 405; el alta sigue en Administración ›
 *     Usuarios porque pide reautenticación y muestra la clave temporal una vez) seguridad.guardar_usuario (@actor_id, @username,
 *     @nombre, @email, @rol_codigo, @activo, @motivo, @ip_origen). :id = usuario_id GUID; clave username (no cambia). Campos:
 *     username (clave), nombre, email (opcional; vacío = quitar → ''), rol (lista de roles activos, valor = código; el usuario
 *     queda con ESE único rol), activo (sí/no; sin valor = sin cambio). NULL = sin cambio. Errores del SP: 400/403/404/409.
 *   Permisos sigue en V (los permisos por pestaña se editan en Administración › Roles, seguridad.guardar_permisos_pestana).
 *
 * 2c-8 = sector Producción (11/12/2026). Dos tablas con editor (H); las demás en solo lectura (V) en Tablas:
 *   ProduccionProductos y ProduccionFormatos (F07: VAE, alta y edición, :id = producto_id / formato_id INT, con @motivo):
 *     Productos produccion.guardar_producto: nombre (único; obligatorio al crear), espesor_mm (> 0, 4,1), esmalte_g_m2 (> 0, 6,1),
 *     absorcion (texto ≤ 20). Formatos produccion.guardar_formato: ancho_cm y largo_cm (1–999, obligatorios al crear; el código
 *     «60×60» y el área los calcula la base). NULL al editar = sin cambio. Duplicado → 409 del SP.
 *   ProgramasMensuales, ProduccionLotes, ProduccionLoteCierre: se cargan y mueven en la pestaña Producción (Pegar programa,
 *     acciones del lote y cierre), que pide reautenticación y nota; no se duplican aquí. Su /formulario responde 404.
 *   CapacidadLineaFormato (H) produccion.guardar_capacidad_formato (@actor_id, @linea_id, @piezas_min, @formato_id, @formato,
 *     @vigente_desde, @ip_origen, @motivo): linea_id (líneas activas, valor GUID, etiqueta código), formato_id
 *     (ProduccionFormatos, etiqueta codigo «60×60»), piezas_min (> 0, decimal), vigente_desde (fecha; vacío = hoy UTC). Cierra la
 *     vigente del mismo par; misma cifra = sin cambio; vigencia ≤ la vigente → 409 del SP. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION.
 *   CalendarioLineas (H) produccion.guardar_calendario_lineas (@actor_id, @linea_id, @desde, @hasta, @estado, @motivo, @origen,
 *     @ip_origen): linea_id (líneas activas), desde (fecha, obligatoria), hasta (fecha; vacío = sin fin), estado ACTIVA|
 *     APAGADA_PROGRAMA|PARO_PROGRAMADO. Las fechas son días de Colombia: el backend las manda como 'AAAA-MM-DDT05:00:00' UTC
 *     (como el minado: 2026-07-01 05:00). hasta excluido. @motivo = el motivo del formulario; @origen = 'MANUAL'.
 *     Solape → 409 del SP (parte el vigente o recorta cerrados; nunca borra).
 */

export type TipoCampo = 'texto' | 'numero' | 'fecha' | 'lista' | 'booleano';

export interface OpcionCampo { valor: string; etiqueta: string; }

export interface CampoFormulario {
  nombre: string;          // = nombre del parámetro del SP sin «@» (codigo, alcance, linea_id, kwh, desde…)
  etiqueta: string;        // texto en español para la cabecera
  tipo: TipoCampo;
  obligatorio: boolean;
  opciones?: OpcionCampo[]; // solo tipo 'lista'
  porDefecto?: string | null;
  ayuda?: string;          // title del input (p. ej. «vacío = vigencia abierta»)
  clave?: boolean;         // 2c-2: parte de la clave de la fila; en «Editar» va en solo lectura (el PUT la ignora)
  min?: number;            // 2c-3: rango de un entero (intervalo_envio_min 1–1440); el backend lo valida
  max?: number;
}

export type ValorCampo = string | number | boolean | null;
export type ValoresFila = Record<string, ValorCampo>; // clave = CampoFormulario.nombre

export interface FilaEditable { id: number | string; valores: ValoresFila; } // v2: number en todas salvo Roles y Usuarios (string GUID)

export interface PrecioCelda {
  productoId: number | null;   // null = precio general
  formatoId: number | null;
  productoFormato: string;     // «Kalahari Beige 60×60» o «General»
  calidad: string;             // PRIMERA, SEGUNDA, TERCERA
  calidadActiva: boolean;      // TERCERA = false (V044): fila visible, input deshabilitado «sin precio · desactivada»
  copM2: number | null;        // vigente; null = sin precio
  desde: string | null;        // 'AAAA-MM-DD'
  hasta: string | null;
}

export interface FormularioTabla {
  tabla: string;
  edicion: Edicion;
  campos: CampoFormulario[];
  filasEditables?: FilaEditable[]; // solo VAE
  precios?: PrecioCelda[];         // solo PreciosProducto: combinaciones de ProgramasMensuales ∪ PreciosProducto vigentes
  ivaPct?: number | null;          // solo PreciosProducto
  /** @deprecated v2: el backend ya no lo envía (la ficha USUARIO del formulario no admite POST: 405). Se conserva opcional para no romper. */
  sinAlta?: boolean;
}

export interface GuardarFilas { filas: ValoresFila[]; motivo: string; }
export interface EditarFila { valores: ValoresFila; motivo: string; }
export interface RespuestaGuardado { guardadas: number; }
