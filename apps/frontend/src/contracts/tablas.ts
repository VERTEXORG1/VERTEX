/**
 * Contrato de Administración › Tablas del C3, tanda 2b (fijado por el orquestador, 10/12/2026). El backend lo copia tal cual.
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
 *   Cuerpo NuevaVigencia. Llama sp_vx_parametro_guardar (@clave, @ambito, @ambito_id NULL si GLOBAL, @valor, @motivo,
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
 * caracteres y audita (sp_vx_planta_auditar). THROW 50400 → 400, 50403 → 403, 50404 → 404, 50409 → 409, { error } = mensaje
 * del SP. Validación previa en el backend: tabla con editor, campos conocidos, obligatorios presentes, tipos.
 *   MedidoresEnergia        sp_vx_medidor_guardar           (@medidor_id = :id en PUT)
 *   LecturasMedidorEnergia  sp_vx_medidor_lectura_registrar
 *   TarifasEnergia          sp_vx_tarifa_energia_guardar
 *   CostosUnitarios         sp_vx_costo_unitario_guardar    (valor único o rango mín–máx)
 *   PreciosProducto         sp_vx_precio_producto_guardar   (TERCERA desactivada por V044: el SP la rechaza)
 *   PreciosRepuesto         sp_vx_precio_repuesto_guardar
 * Fechas DATE como 'AAAA-MM-DD' (día de Colombia), sin hora.
 *
 * 2c-2 = sector Planta (Plantas, Areas, Lineas, TramosLinea, CajasInversores, Lugares: VAE; UbicacionesActivo: H).
 *   Estos SP se identifican por códigos, no por id: en PUT el backend lee la fila por :id y toma de ella los campos `clave`
 *   (los que vengan en el cuerpo se ignoran). En edición, NULL en un SP = «sin cambio».
 *   Plantas sp_vx_planta_guardar · Areas sp_vx_area_guardar · Lineas sp_vx_linea_guardar · TramosLinea sp_vx_tramo_guardar ·
 *   CajasInversores sp_vx_caja_guardar (también fija el número de tomas activas) · Lugares sp_vx_lugar_guardar (@lugar_id) ·
 *   UbicacionesActivo sp_vx_equipo_mover (el motivo va en @nota). Tomas queda sin editor: no hay SP por toma (se cuentan en la caja).
 *
 * 2c-3 = sector Red (11/12/2026).
 *   Nodos (VAE, :id = nodo_id GUID, clave mac) sp_vx_nodo_registrar_editar: mac (clave), nombre, tipo (CAJA|PILOTO|RECEPTOR_BANCO),
 *     fecha_instalacion (vacío = hoy al registrar), intervalo_envio_min (1–1440; vacío = parámetro INTERVALO_REGISTRO_MIN),
 *     dispositivo_codigo (lista: Dispositivos NODO activos sin nodo + el del propio nodo; vacío = 'NODO-<MAC>' al registrar,
 *     al editar conserva), lugar_id (vacío en Editar = quitar el lugar → el backend manda -1). firmware_version no se edita
 *     (la informa el ESP32). Ni la lista ni las filas leen Dispositivos.clave_hash.
 *   Dispositivos: SIN editor. No hay SP que lo edite: el dispositivo NODO nace al registrar el nodo y la clave no se toca desde
 *     Tablas (nunca se muestra ni se devuelve).
 *   AsignacionNodoCaja (H): una fila nueva = asignar o retirar. Campos mac (nodos que no son RECEPTOR_BANCO), caja_codigo (cajas
 *     activas; vacío = retirar el nodo de su caja) y confirmar_traslado (sí/no, por defecto no). Caja indicada →
 *     sp_vx_nodo_asignar_caja (cierra la vigente del nodo y de la caja; 409 TRASLADO_/REEMPLAZO_REQUIERE_CONFIRMACION hasta marcar
 *     confirmar_traslado); caja vacía → sp_vx_nodo_retirar_caja (cierra la vigente; historial intacto). Hora = ahora UTC.
 *   PuntosAcceso (VAE, :id = ap_id, clave planta_codigo + nombre) sp_vx_punto_acceso_guardar: planta_codigo y nombre (clave), bssid
 *     (12 hex, con o sin «:»/«-»), lado_codigo (LADO_PLANTA), referencia, activo. NULL = sin cambio (bssid y referencia no se vacían).
 *
 * 2c-4 = sector Parámetros y catálogos (11/12/2026). ParametrosHistorial ya tenía editor (tanda 2); los espejos (V) y
 *   GraficasGuardadas siguen en solo lectura; Variables queda sin editor (no hay SP: SP nuevo, agente 09, «sí» aparte).
 *   Los tres SP se identifican por código (porFila, NULL = sin cambio):
 *   CatalogosValores (:id = valor_id) sp_vx_catalogo_valor_guardar: catalogo y codigo (clave; catalogo = lista de los existentes,
 *     en Agregar se puede escribir uno nuevo: tipo texto), nombre (obligatorio), orden (vacío = el siguiente), activo.
 *   TiposEquipo (:id = tipo_equipo_id GUID) sp_vx_tipo_equipo_guardar: codigo (clave), nombre, descripcion, es_movil, usa_roles,
 *     prefijo_codigo, activo.
 *   PerfilesEquipo (:id = perfil_id GUID) sp_vx_perfil_equipo_guardar: codigo (clave), tipo_equipo_codigo (clave: no cambia
 *     después de crearse), nombre, descripcion, motores_esperados, sondas_esperadas, tomas_esperadas, funciones (texto: códigos
 *     de FuncionesMotor separados por coma; si se envía REEMPLAZA las del perfil), activo.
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

export interface FilaEditable { id: number | string; valores: ValoresFila; } // string = PK GUID (Areas)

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
}

export interface GuardarFilas { filas: ValoresFila[]; motivo: string; }
export interface EditarFila { valores: ValoresFila; motivo: string; }
export interface RespuestaGuardado { guardadas: number; }
