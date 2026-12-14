/* Definición de los formularios de edición (esquema v2). Cada campo = un parámetro del SP _v2 (sin «@»), salvo los campos
   «selector» (objeto, accion, ficha…) que eligen el SP en spSegun. Todo el SQL es fijo; los valores de la petición solo viajan
   como parámetros tipados de mssql. */
import sql from 'mssql';
import { ReglaError } from '../identity/identity.repository';
import type { Parametro } from '../admin-planta/admin-planta.db';
import type { CampoFormulario, Edicion, ValoresFila } from './admin-tablas.types';

/** Tipo SQL del parámetro: int · guid · bit · date · varchar:N · nvarchar:N · dec:P:S */
export interface CampoDef extends CampoFormulario {
  sql: string;
  /** Fuente de opciones leídas de la base (repositorio.leerOpciones) */
  fuente?: string;
  /** 2c-2: '' (cadena vacía enviada) se manda tal cual al SP, que lo entiende como «desligar»; ausente/null = sin cambio */
  vacioDesliga?: boolean;
  /** 2c-3: '' (cadena vacía enviada) se manda al SP como este valor (p. ej. -1 = quitar el lugar); ausente/null = sin cambio */
  vacioValor?: number | string;
  /** 2c-3: rango entero permitido para tipo 'numero' con sql 'int' */
  min?: number;
  max?: number;
  /** 2c-5: '' y también null/ausente se mandan como '' (con vacioDesliga): «retirar» en un historial */
  nuloDesliga?: boolean;
  /** 2c-5: el valor 'marca|modelo' (exactamente un '|') se parte en los parámetros @marca y @modelo; el campo no es parámetro */
  marcaModelo?: boolean;
  /** 2c-6: el campo solo viaja al agregar (POST); en el PUT se ignora (rol, principal, dueño y base del plan) */
  soloAlAgregar?: boolean;
  /** 2c-6: el campo solo viaja al editar (PUT); en el POST se ignora */
  soloAlEditar?: boolean;
  /** 2c-8: fecha 'AAAA-MM-DD' = día de Colombia; se manda como datetime2 'AAAA-MM-DDT05:00:00' UTC (sql 'datetime2') */
  fechaColombia?: boolean;
}

/** SP elegido y sus parámetros de campo; motivoParam cambia el nombre del parámetro del motivo; sinExtra omite @planta_codigo de la fila (PUT) */
export interface SeleccionSp { sp: string; params: Parametro[]; motivoParam?: string; sinExtra?: boolean }

export interface FormularioDef {
  tabla: string;
  edicion: Edicion;
  sp: string;
  campos: CampoDef[];
  /** Parámetro del SP que lleva el :id del PUT (solo VAE) */
  idParam?: string;
  /** 2c-2: el PUT lee la fila por :id (repo.leerFilasEditables) y toma de ella los campos `clave`; el cuerpo no los cambia */
  porFila?: boolean;
  /** 2c-2: el SP además recibe @planta_codigo (de la fila) aunque no sea un campo del formulario */
  plantaDeFila?: boolean;
  /** Nombre del parámetro del motivo (por defecto «motivo»; sp_vx_equipo_mover lo recibe como «nota») */
  motivoParam?: string;
  /** 2c-3: elige el SP y los parámetros de campo según los valores de la fila (p. ej. asignar o retirar caja) */
  spSegun?: (params: Parametro[]) => SeleccionSp;
  /** 2c-5: igual que spSegun pero para el PUT (editar); si falta, el PUT usa `sp` */
  spEditarSegun?: (params: Parametro[]) => SeleccionSp;
  /** 2c-6: el SP no recibe @motivo: el motivo se pide y se valida igual, pero no viaja (hoy ninguna tabla lo usa) */
  sinMotivo?: boolean;
  /** F07: tabla VAE sin alta desde Tablas (Usuarios): el POST responde 405 */
  sinAlta?: boolean;
  /** 2c-6: el POST añade @planta_codigo = la única planta activa (si hay linea_codigo y no hay una sola, 400) */
  plantaUnica?: boolean;
  /** 2c-8: parámetros fijos que el POST añade siempre (p. ej. @origen = 'MANUAL'); no son campos del formulario */
  fijos?: Parametro[];
}

const LISTA_FIJA = (valores: string[]) => valores.map((v) => ({ valor: v, etiqueta: v }));
const fecha = (nombre: string, etiqueta: string, obligatorio: boolean, ayuda?: string): CampoDef => ({ nombre, etiqueta, tipo: 'fecha', obligatorio, sql: 'date', ...(ayuda ? { ayuda } : {}) });
const fuenteTexto: CampoDef = { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'texto', obligatorio: true, sql: 'nvarchar:300' };
const estimado: CampoDef = { nombre: 'es_estimado', etiqueta: 'Estimado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' };
const plantaOpc = (obligatorio: boolean): CampoDef => ({ nombre: 'planta_num', etiqueta: 'Planta', tipo: 'lista', obligatorio, sql: 'tinyint', fuente: 'plantas' });
const num = (nombre: string, etiqueta: string, obligatorio: boolean, p: number, s: number, ayuda?: string): CampoDef =>
  ({ nombre, etiqueta, tipo: 'numero', obligatorio, sql: `dec:${p}:${s}`, ...(ayuda ? { ayuda } : {}) });

const txt = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'texto', obligatorio, sql: spec, ...extra });
const lista = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, fuente: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'lista', obligatorio, sql: spec, fuente, ...extra });
const ent = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'numero', obligatorio, sql: spec, ...extra });
const bool = (nombre: string, etiqueta: string): CampoDef => ({ nombre, etiqueta, tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' });
const plantaCod: CampoDef = lista('planta_codigo', 'Planta', false, 'varchar:20', 'plantas_cod', { clave: true });

/** Selección de campos por nombre y utilidades para armar la lista de parámetros de cada SP */
const pick = (params: Parametro[], nombres: string[]): Parametro[] => params.filter((p) => nombres.includes(p[0]));
const valorDe = (params: Parametro[], nombre: string): unknown => params.find((p) => p[0] === nombre)?.[2];
const hay = (v: unknown) => v !== undefined && v !== null && v !== '';
const exigir = (params: Parametro[], nombre: string, etiqueta: string): void => {
  if (!hay(valorDe(params, nombre))) throw new ReglaError(400, `${etiqueta}: es obligatorio.`);
};
/** Renombra un parámetro (el campo del formulario → el parámetro del SP) */
const ren = (params: Parametro[], de: string, a: string): Parametro[] => params.filter((p) => p[0] === de).map((p) => [a, p[1], p[2]] as Parametro);

export const FORMULARIOS: Record<string, FormularioDef> = {
  // ───── Energía ─────
  // Medidores: sin tabla propia en v2 (el medidor es la clave de cada lectura): no hay formulario MedidoresEnergia
  // (sp_vx_medidor_guardar_v2 solo responde 50400). Se registra la lectura con el medidor_codigo.
  LecturasMedidorEnergia: {
    tabla: 'LecturasMedidorEnergia', edicion: 'H', sp: 'dbo.sp_vx_medidor_lectura_registrar_v2',
    campos: [
      txt('medidor_codigo', 'Medidor', true, 'varchar:20', { ayuda: 'código del medidor; el medidor ya no es una tabla: es la clave de la lectura' }),
      { nombre: 'alcance', etiqueta: 'Alcance', tipo: 'lista', obligatorio: true, sql: 'varchar:6', opciones: LISTA_FIJA(['LINEA', 'AREA', 'PLANTA']) },
      lista('sistema_id', 'Sistema', false, 'smallint', 'sistemas_lineas', { ayuda: 'obligatorio con alcance LINEA; prohibido con AREA o PLANTA' }),
      fecha('periodo_desde', 'Periodo desde', true),
      fecha('periodo_hasta', 'Periodo hasta', true),
      num('kwh', 'kWh', true, 12, 1),
      { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'lista', obligatorio: true, sql: 'varchar:10', opciones: LISTA_FIJA(['CONTADOR', 'FACTURA', 'MINADO']) },
    ],
  },
  // CostosUnitarios absorbe TarifasEnergia: con «COP/kWh» se guarda una tarifa (sp_vx_tarifa_energia_guardar_v2);
  // con «Concepto» un costo (sp_vx_costo_unitario_guardar_v2).
  CostosUnitarios: {
    tabla: 'CostosUnitarios', edicion: 'H', sp: 'dbo.sp_vx_costo_unitario_guardar_v2',
    campos: [
      { nombre: 'concepto', etiqueta: 'Concepto (costo)', tipo: 'lista', obligatorio: false, sql: 'varchar:30', fuente: 'cat:CONCEPTO_COSTO', ayuda: 'solo para costos; vacío si es una tarifa' },
      { nombre: 'franja', etiqueta: 'Franja (tarifa)', tipo: 'lista', obligatorio: false, sql: 'varchar:30', fuente: 'cat:FRANJA_TARIFA', ayuda: 'solo para tarifas; vacío = UNICA' },
      num('cop_kwh', 'COP/kWh (tarifa)', false, 10, 2, 'solo para tarifas'),
      num('valor_cop', 'Valor COP', false, 12, 2, 'costo: valor único o rango mínimo–máximo'),
      num('valor_min_cop', 'Mínimo COP', false, 12, 2, 'costo: valor único o rango mínimo–máximo'),
      num('valor_max_cop', 'Máximo COP', false, 12, 2, 'costo: valor único o rango mínimo–máximo'),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, estimado, plantaOpc(false),
    ],
    spSegun: (params) => {
      const costo = ['concepto', 'valor_cop', 'valor_min_cop', 'valor_max_cop'].some((n) => hay(valorDe(params, n)));
      if (hay(valorDe(params, 'cop_kwh'))) {
        if (costo) throw new ReglaError(400, 'Indica una tarifa (COP/kWh) o un costo (concepto y valor), no ambos.');
        const base = pick(params, ['desde', 'cop_kwh', 'fuente', 'planta_num', 'hasta', 'es_estimado']);
        const franja = params.find((p) => p[0] === 'franja');
        return { sp: 'dbo.sp_vx_tarifa_energia_guardar_v2', params: [...base, ['franja', sql.VarChar(30), hay(franja?.[2]) ? franja?.[2] : 'UNICA']] };
      }
      if (!hay(valorDe(params, 'concepto'))) throw new ReglaError(400, 'Indica la tarifa (COP/kWh) o el concepto del costo.');
      if (hay(valorDe(params, 'franja'))) throw new ReglaError(400, 'La franja solo aplica a las tarifas.');
      return { sp: 'dbo.sp_vx_costo_unitario_guardar_v2', params: pick(params, ['concepto', 'valor_cop', 'valor_min_cop', 'valor_max_cop', 'desde', 'hasta', 'fuente', 'es_estimado', 'planta_num']) };
    },
  },
  PreciosProducto: {
    tabla: 'PreciosProducto', edicion: 'H', sp: 'dbo.sp_vx_precio_producto_guardar_v2',
    campos: [
      { nombre: 'producto_id', etiqueta: 'Producto', tipo: 'lista', obligatorio: false, sql: 'int', fuente: 'productos' },
      { nombre: 'formato_id', etiqueta: 'Formato', tipo: 'lista', obligatorio: false, sql: 'int', fuente: 'formatos' },
      { nombre: 'calidad', etiqueta: 'Calidad', tipo: 'lista', obligatorio: true, sql: 'varchar:30', fuente: 'cat:CALIDAD_PRODUCTO' },
      num('cop_m2', 'COP/m² (sin IVA)', true, 12, 2),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, estimado,
    ],
  },
  PreciosRepuesto: {
    tabla: 'PreciosRepuesto', edicion: 'H', sp: 'dbo.sp_vx_precio_repuesto_guardar_v2',
    campos: [
      { nombre: 'repuesto_id', etiqueta: 'Repuesto', tipo: 'lista', obligatorio: true, sql: 'smallint', fuente: 'repuestos' },
      num('cop_unidad', 'COP/unidad', true, 12, 2),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, plantaOpc(false),
    ],
  },
  // ───── Planta: los SP se identifican por códigos; el PUT toma las claves de la fila (porFila) ─────
  Plantas: {
    tabla: 'Plantas', edicion: 'VAE', sp: 'dbo.sp_vx_planta_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('ciudad', 'Ciudad', false, 'nvarchar:80'),
      txt('zona_horaria', 'Zona horaria', false, 'varchar:40'),
      txt('moneda', 'Moneda', false, 'varchar:3'),
      bool('opera_24_7', 'Opera 24/7'),
      bool('activo', 'Activo'),
    ],
  },
  // Areas → Secciones (sp_vx_area_guardar_v2); Secciones no tiene descripción ni totalizador
  Secciones: {
    tabla: 'Secciones', edicion: 'VAE', sp: 'dbo.sp_vx_area_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      { ...plantaCod },
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      ent('orden', 'Orden', false, 'tinyint', { ayuda: 'vacío = el siguiente' }),
      bool('activo', 'Activo'),
    ],
  },
  // Lineas → Sistemas (sp_vx_linea_guardar_v2); area_codigo = código de la sección
  Sistemas: {
    tabla: 'Sistemas', edicion: 'VAE', sp: 'dbo.sp_vx_linea_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      { ...plantaCod },
      ent('numero', 'Número', false, 'tinyint', { ayuda: 'vacío = el siguiente de la planta' }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('area_codigo', 'Sección', false, 'varchar:30', 'secciones_cod'),
      lista('lado_codigo', 'Lado', false, 'varchar:30', 'cat:LADO_PLANTA'),
      txt('centro_costo', 'Centro de costo', false, 'varchar:20'),
      { nombre: 'tipo', etiqueta: 'Tipo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['transporte', 'proceso', 'almacenamiento']), ayuda: 'vacío = transporte al crear' },
      bool('activo', 'Activo'),
    ],
  },
  // TramosLinea → Tramos (sp_vx_tramo_guardar_v2); linea_codigo = código del sistema; «proceso» se reemplaza por «tipo»
  Tramos: {
    tabla: 'Tramos', edicion: 'VAE', sp: 'dbo.sp_vx_tramo_guardar_v2', porFila: true, plantaDeFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      lista('linea_codigo', 'Sistema', true, 'varchar:30', 'sistemas_cod', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      ent('orden', 'Orden', false, 'smallint', { ayuda: 'vacío = el siguiente del sistema' }),
      { nombre: 'tipo', etiqueta: 'Tipo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['tramo_linea', 'mesa', 'surtidor', 'ducto', 'banda']), ayuda: 'vacío = tramo_linea al crear' },
      num('longitud_m', 'Longitud (m)', false, 7, 2),
      num('velocidad_nominal_m_min', 'Velocidad nominal (m/min)', false, 6, 2),
      num('m_min_por_hz', 'm/min por Hz', false, 8, 4, 'vacío = velocidad ÷ frecuencia nominal del sistema'),
      bool('activo', 'Activo'),
    ],
  },
  // CajasInversores + Nodos + AsignacionNodoCaja → Cajas: la caja lleva su ESP32 (mac, firmware, intervalo).
  // POST/PUT = sp_vx_caja_guardar_v2; PUT con «mac_nuevo» = sp_vx_nodo_asignar_caja_v2 (reemplaza el ESP32 de la caja).
  Cajas: {
    tabla: 'Cajas', edicion: 'VAE', sp: 'dbo.sp_vx_caja_guardar_v2', porFila: true, plantaDeFila: true,
    campos: [
      lista('sistema_codigo', 'Sistema', true, 'varchar:30', 'sistemas_cod', { clave: true }),
      ent('posicion', 'Posición', true, 'tinyint', { clave: true }),
      txt('codigo', 'Código de la caja', false, 'varchar:8', { clave: true, soloAlEditar: true, ayuda: 'lo calcula el sistema (L<n>-C<pp>); solo lectura' }),
      lista('tramo_codigo', 'Tramo', false, 'varchar:20', 'tramos_cod', { ayuda: 'vacío = sin tramo', vacioDesliga: true }),
      txt('observaciones', 'Observaciones', false, 'nvarchar:500'),
      txt('guardamotor_riel', 'Guardamotor / riel', false, 'nvarchar:40'),
      txt('mac', 'MAC del ESP32', true, 'varchar:12', { clave: true, ayuda: '12 hexadecimales sin separadores; en una caja existente no cambia aquí (usar «MAC nueva»)' }),
      txt('firmware', 'Firmware', false, 'varchar:40'),
      ent('intervalo_envio_min', 'Intervalo de envío (min)', false, 'smallint', { min: 1, max: 1440, ayuda: 'de 1 a 1440; vacío = parámetro INTERVALO_ENVIO_MIN' }),
      bool('activa', 'Activa'),
      txt('mac_nuevo', 'MAC nueva (reemplazar ESP32)', false, 'varchar:17', { soloAlEditar: true, ayuda: 'solo al editar: cambia el ESP32 de la caja' }),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', soloAlEditar: true },
    ],
    spEditarSegun: (params) => {
      if (hay(valorDe(params, 'mac_nuevo'))) {
        return {
          sp: 'dbo.sp_vx_nodo_asignar_caja_v2',
          params: [...ren(params, 'mac_nuevo', 'mac'), ...ren(params, 'codigo', 'caja_codigo'), ...pick(params, ['confirmar_traslado', 'firmware'])],
          sinExtra: true,
        };
      }
      return { sp: 'dbo.sp_vx_caja_guardar_v2', params: params.filter((p) => !['codigo', 'mac_nuevo', 'confirmar_traslado'].includes(p[0])) };
    },
  },
  // Lugares → Ubicaciones (sp_vx_lugar_guardar_v2); sin caja ni tramo
  Ubicaciones: {
    tabla: 'Ubicaciones', edicion: 'VAE', sp: 'dbo.sp_vx_lugar_guardar_v2', idParam: 'lugar_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('tipo_codigo', 'Tipo', true, 'varchar:30', 'cat:TIPO_LUGAR'),
      lista('padre_codigo', 'Dentro de', false, 'varchar:20', 'ubicaciones_cod', { ayuda: 'vacío = sin padre', vacioDesliga: true }),
      lista('linea_codigo', 'Sistema', false, 'varchar:30', 'sistemas_cod', { vacioDesliga: true }),
      txt('referencia', 'Referencia', false, 'nvarchar:200'),
      num('x_m', 'X (m)', false, 7, 2), num('y_m', 'Y (m)', false, 7, 2),
      num('ancho_m', 'Ancho (m)', false, 7, 2), num('alto_m', 'Alto (m)', false, 7, 2),
      bool('activa', 'Activa'),
    ],
  },
  // UbicacionesActivo + TomaInversorHistorial → MovimientosEquipo (accion MOVER = sp_vx_equipo_mover_v2; ASIGNAR_TOMA = sp_vx_inversor_asignar_toma_v2)
  MovimientosEquipo: {
    tabla: 'MovimientosEquipo', edicion: 'H', sp: 'dbo.sp_vx_equipo_mover_v2',
    campos: [
      { nombre: 'accion', etiqueta: 'Acción', tipo: 'lista', obligatorio: true, sql: 'varchar:12', opciones: LISTA_FIJA(['MOVER', 'ASIGNAR_TOMA']), porDefecto: 'MOVER', ayuda: 'MOVER: poner un equipo en una ubicación o inversor · ASIGNAR_TOMA: poner un inversor en la posición de una caja' },
      { nombre: 'tipo_activo', etiqueta: 'Tipo de activo', tipo: 'lista', obligatorio: false, sql: 'varchar:10', opciones: LISTA_FIJA(['EQUIPO']), porDefecto: 'EQUIPO', ayuda: 'MOVER: solo EQUIPO' },
      lista('activo_id', 'Equipo', false, 'varchar:40', 'equipos', { ayuda: 'MOVER: código del equipo' }),
      lista('ubicacion_id', 'Ubicación', false, 'smallint', 'ubicaciones_id', { ayuda: 'MOVER: opcional si se da el inversor' }),
      { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'lista', obligatorio: false, sql: 'varchar:7', opciones: LISTA_FIJA(['MANUAL', 'BALIZA', 'SONDA']), porDefecto: 'MANUAL' },
      fecha('desde', 'Desde', false, 'MOVER: vacío = ahora'),
      ent('confianza_pct', 'Confianza (%)', false, 'tinyint', { ayuda: 'MOVER: obligatoria si la fuente es BALIZA o SONDA (0–100)' }),
      lista('inversor_num', 'Inversor', false, 'smallint', 'inversores_num', { ayuda: 'MOVER: inversor donde queda el equipo' }),
      lista('motor_id', 'Motor', false, 'smallint', 'motores_id', { ayuda: 'MOVER: motor conectado al inversor en el tramo' }),
      lista('serie', 'Inversor (serie)', false, 'varchar:50', 'inversores', { ayuda: 'ASIGNAR_TOMA' }),
      lista('caja_codigo', 'Caja', false, 'varchar:8', 'cajas_activas', { ayuda: 'ASIGNAR_TOMA' }),
      ent('toma_numero', 'Posición en la caja', false, 'tinyint', { ayuda: 'ASIGNAR_TOMA: posición (toma) de la caja' }),
      lista('cero_codigo', 'Equipo (CERO)', false, 'varchar:30', 'equipos_cero', { ayuda: 'ASIGNAR_TOMA: vacío = toma sin CERO' }),
      lista('motor_codigo', 'Motor', false, 'varchar:30', 'motores', { ayuda: 'ASIGNAR_TOMA' }),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', ayuda: 'ASIGNAR_TOMA' },
    ],
    spSegun: (params) => {
      const accion = valorDe(params, 'accion');
      if (accion === 'ASIGNAR_TOMA') {
        for (const [n, e] of [['serie', 'Inversor (serie)'], ['caja_codigo', 'Caja'], ['toma_numero', 'Posición en la caja']] as const) exigir(params, n, e);
        return { sp: 'dbo.sp_vx_inversor_asignar_toma_v2', params: pick(params, ['serie', 'caja_codigo', 'toma_numero', 'cero_codigo', 'motor_codigo', 'confirmar_traslado']) };
      }
      exigir(params, 'activo_id', 'Equipo');
      if (!hay(valorDe(params, 'ubicacion_id')) && !hay(valorDe(params, 'inversor_num'))) throw new ReglaError(400, 'Indica la ubicación o el inversor.');
      return { sp: 'dbo.sp_vx_equipo_mover_v2', params: pick(params, ['tipo_activo', 'activo_id', 'ubicacion_id', 'fuente', 'confianza_pct', 'desde', 'inversor_num', 'motor_id']), motivoParam: 'nota' };
    },
  },
  // ───── Red ─────
  // Nodos, Dispositivos y AsignacionNodoCaja ya no existen: el ESP32 es parte de la caja (formulario Cajas).
  // sp_vx_nodo_retirar_caja_v2 solo responde 50400 (el ESP32 no se retira): no hay formulario.
  PuntosAcceso: {
    tabla: 'PuntosAcceso', edicion: 'VAE', sp: 'dbo.sp_vx_punto_acceso_guardar_v2', porFila: true,
    campos: [
      { ...plantaCod },
      txt('nombre', 'Nombre', true, 'varchar:20', { clave: true }),
      txt('bssid', 'BSSID', false, 'varchar:17'),
      lista('lado_codigo', 'Lado', false, 'varchar:30', 'cat:LADO_PLANTA'),
      txt('referencia', 'Referencia', false, 'nvarchar:200'),
      bool('activo', 'Activo'),
    ],
  },
  // ───── Parámetros y catálogos ─────
  Catalogos: {
    tabla: 'Catalogos', edicion: 'VAE', sp: 'dbo.sp_vx_catalogo_valor_guardar_v2', porFila: true,
    campos: [
      txt('catalogo', 'Catálogo', true, 'varchar:30', { clave: true, ayuda: 'LADO_PLANTA, TIPO_LUGAR…; uno nuevo nace con su primer valor' }),
      txt('codigo', 'Código', true, 'varchar:80', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:300'),
      ent('orden', 'Orden', false, 'smallint', { ayuda: 'vacío = el siguiente' }),
      bool('activo', 'Activo'),
    ],
  },
  // TiposEquipo absorbe PerfilesEquipo: cada fila es un perfil (CERO_SIMPLE…) de un grupo (CERO…).
  // Con «grupo» (tipo_equipo_codigo) = sp_vx_perfil_equipo_guardar_v2; sin él al agregar = sp_vx_tipo_equipo_guardar_v2 (crea un grupo nuevo).
  TiposEquipo: {
    tabla: 'TiposEquipo', edicion: 'VAE', sp: 'dbo.sp_vx_perfil_equipo_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      lista('tipo_equipo_codigo', 'Grupo', false, 'varchar:30', 'tipos_equipo_grupo', { clave: true, ayuda: 'vacío al agregar = crear un grupo nuevo con este código' }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('descripcion', 'Descripción', false, 'nvarchar:500'),
      ent('motores_esperados', 'Motores esperados', false, 'tinyint'),
      ent('sondas_esperadas', 'Sondas esperadas', false, 'tinyint'),
      ent('inversores_esperados', 'Inversores esperados', false, 'tinyint'),
      txt('funciones', 'Funciones', false, 'varchar:400', { ayuda: 'códigos de FuncionesMotor separados por coma; si se envía reemplaza las del perfil' }),
      { nombre: 'es_movil', etiqueta: 'Es móvil (grupo nuevo)', tipo: 'booleano', obligatorio: false, sql: 'bit', soloAlAgregar: true, ayuda: 'solo al crear un grupo nuevo' },
      { nombre: 'usa_roles', etiqueta: 'Usa roles (grupo nuevo)', tipo: 'booleano', obligatorio: false, sql: 'bit', soloAlAgregar: true, ayuda: 'solo al crear un grupo nuevo' },
      txt('prefijo_codigo', 'Prefijo de código (grupo nuevo)', false, 'varchar:10', { soloAlAgregar: true, ayuda: 'solo al crear un grupo nuevo' }),
      bool('activo', 'Activo'),
    ],
    spSegun: (params) => {
      if (hay(valorDe(params, 'tipo_equipo_codigo'))) {
        return { sp: 'dbo.sp_vx_perfil_equipo_guardar_v2', params: pick(params, ['codigo', 'tipo_equipo_codigo', 'nombre', 'descripcion', 'motores_esperados', 'sondas_esperadas', 'inversores_esperados', 'funciones', 'activo']) };
      }
      return { sp: 'dbo.sp_vx_tipo_equipo_guardar_v2', params: pick(params, ['codigo', 'nombre', 'descripcion', 'es_movil', 'usa_roles', 'prefijo_codigo', 'activo']) };
    },
    spEditarSegun: (params) => ({ sp: 'dbo.sp_vx_perfil_equipo_guardar_v2', params: pick(params, ['codigo', 'tipo_equipo_codigo', 'nombre', 'descripcion', 'motores_esperados', 'sondas_esperadas', 'inversores_esperados', 'funciones', 'activo']) }),
  },

  // ───── Eléctrico ─────
  Motores: {
    tabla: 'Motores', edicion: 'VAE', sp: 'dbo.sp_vx_motor_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('funcion_codigo', 'Función', true, 'varchar:20', 'funciones_motor'),
      lista('tipo_equipo_codigo', 'Grupo de equipo', false, 'varchar:30', 'tipos_equipo_grupo', { ayuda: 'solo si la función existe en varios grupos' }),
      txt('marca', 'Marca', false, 'nvarchar:40'),
      txt('modelo', 'Modelo', false, 'nvarchar:100'),
      txt('fabricante', 'Fabricante', false, 'nvarchar:100'),
      num('potencia_kw', 'Potencia (kW)', false, 8, 3),
      num('rpm_nominal', 'RPM nominal', false, 8, 2),
      { nombre: 'tiene_reductor', etiqueta: 'Tiene reductor', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      num('corriente_nominal_a', 'Corriente nominal (A)', false, 6, 2),
      ent('voltaje_nominal_v', 'Voltaje nominal (V)', false, 'smallint'),
      num('frecuencia_nominal_hz', 'Frecuencia nominal (Hz)', false, 4, 1),
      ent('polos', 'Polos', false, 'tinyint'),
      num('factor_potencia', 'Factor de potencia', false, 3, 2),
      num('eficiencia_pct', 'Eficiencia (%)', false, 4, 1),
      num('factor_servicio', 'Factor de servicio', false, 3, 2),
      { nombre: 'placa_verificada', etiqueta: 'Placa verificada', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'exige la corriente nominal' },
      { nombre: 'conexion', etiqueta: 'Conexión', tipo: 'lista', obligatorio: false, sql: 'varchar:4', opciones: LISTA_FIJA(['Y', 'D', 'D_Y']) },
      txt('regimen_alterno_json', 'Régimen alterno (JSON)', false, 'nvarchar:600'),
      num('corriente_nominal_alt_a', 'Corriente nominal alterna (A)', false, 6, 2),
      ent('voltaje_trabajo_v', 'Voltaje de trabajo (V)', false, 'smallint'),
      txt('clase_eficiencia', 'Clase de eficiencia', false, 'varchar:4'),
      txt('montaje', 'Montaje', false, 'varchar:12'),
      txt('grado_ip', 'Grado IP', false, 'varchar:4'),
      txt('clase_aislamiento', 'Clase de aislamiento', false, 'varchar:1'),
      txt('servicio', 'Servicio', false, 'varchar:8'),
      txt('rodamiento_de', 'Rodamiento DE', false, 'varchar:20'),
      txt('rodamiento_nde', 'Rodamiento NDE', false, 'varchar:20'),
      num('peso_kg', 'Peso (kg)', false, 5, 1),
      txt('fabricado', 'Fabricado', false, 'varchar:7', { ayuda: 'aaaa-mm' }),
      bool('activo', 'Activo'),
    ],
  },
  // FuncionesMotor ahora cuelga del tipo (perfil) de equipo: tipo_equipo_codigo = código de TiposEquipo
  FuncionesMotor: {
    tabla: 'FuncionesMotor', edicion: 'VAE', sp: 'dbo.sp_vx_funcion_motor_guardar_v2', porFila: true,
    campos: [
      lista('tipo_equipo_codigo', 'Tipo de equipo', true, 'varchar:30', 'tipos_equipo_codigo', { clave: true }),
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:60'),
      bool('activo', 'Activo'),
    ],
  },
  ModelosInversor: {
    tabla: 'ModelosInversor', edicion: 'VAE', sp: 'dbo.sp_vx_modelo_inversor_guardar_v2', porFila: true,
    campos: [
      txt('marca', 'Marca', true, 'nvarchar:60', { clave: true }),
      txt('modelo', 'Modelo', true, 'nvarchar:60', { clave: true }),
      { nombre: 'protocolo', etiqueta: 'Protocolo', tipo: 'lista', obligatorio: false, sql: 'varchar:12', opciones: LISTA_FIJA(['MODBUS_RTU', 'MODBUS_TCP', 'OTRO']), ayuda: 'obligatorio al crear' },
      txt('funciones_modbus', 'Funciones Modbus', false, 'varchar:20'),
      ent('baudios', 'Baudios', false, 'int', { min: 1, max: 4000000 }),
      { nombre: 'paridad', etiqueta: 'Paridad', tipo: 'lista', obligatorio: false, sql: 'varchar:1', opciones: LISTA_FIJA(['N', 'E', 'O']) },
      txt('notas', 'Notas', false, 'nvarchar:600'),
      bool('activo', 'Activo'),
    ],
  },
  MapaRegistrosInversor: {
    tabla: 'MapaRegistrosInversor', edicion: 'H', sp: 'dbo.sp_vx_mapa_registros_guardar_v2',
    campos: [
      lista('modelo_inversor', 'Modelo de inversor', true, 'nvarchar:121', 'modelos_inversor', { marcaModelo: true }),
      lista('variable_codigo', 'Variable', true, 'varchar:60', 'variables_cod'),
      txt('registro', 'Registro', false, 'varchar:12', { ayuda: 'obligatorio al crear (p. ej. U1-03 o 0x0031)' }),
      txt('registro_alto', 'Registro alto', false, 'varchar:12'),
      { nombre: 'tipo_dato', etiqueta: 'Tipo de dato', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['UINT16', 'INT16', 'UINT32', 'BITS']) },
      num('escala', 'Escala', false, 12, 6),
      txt('columna_lectura', 'Columna de lectura', false, 'nvarchar:128'),
      { nombre: 'confirmado', etiqueta: 'Confirmado', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
  },
  // CodigosFallaInversor → CodigosFalla
  CodigosFalla: {
    tabla: 'CodigosFalla', edicion: 'VAE', sp: 'dbo.sp_vx_codigo_falla_guardar_v2', porFila: true,
    campos: [
      lista('modelo_inversor', 'Modelo de inversor', true, 'nvarchar:121', 'modelos_inversor', { marcaModelo: true, clave: true }),
      txt('sigla', 'Sigla', true, 'varchar:8', { clave: true }),
      txt('descripcion', 'Descripción', false, 'nvarchar:400', { ayuda: 'obligatoria al crear' }),
      { nombre: 'grupo', etiqueta: 'Grupo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['SOBRECORRIENTE', 'TENSION', 'TERMICA', 'SOBRECARGA', 'COMUNICACION', 'OTRA']), ayuda: 'obligatorio al crear' },
      { nombre: 'es_alarma', etiqueta: 'Es alarma', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      ent('valor_registro', 'Valor del registro', false, 'smallint'),
    ],
  },
  // En v2 el inversor es la toma: nace dentro de una caja (caja_codigo + posicion_en_caja, solo al agregar) y ya no lleva motor
  Inversores: {
    tabla: 'Inversores', edicion: 'VAE', sp: 'dbo.sp_vx_inversor_registrar_v2', porFila: true,
    campos: [
      txt('serie', 'Serie', true, 'varchar:50', { clave: true }),
      lista('modelo', 'Modelo', true, 'nvarchar:100', 'modelos_inversor_nombre'),
      txt('marca', 'Marca', false, 'nvarchar:60', { ayuda: 'solo para desambiguar si el modelo existe en varias marcas' }),
      ent('corriente_nominal_ca', 'Corriente nominal CA (A)', false, 'smallint'),
      ent('corriente_motor_programada_ca', 'Corriente de motor programada CA (A)', false, 'smallint'),
      ent('direccion_modbus', 'Dirección Modbus', false, 'tinyint', { min: 1, max: 247, ayuda: 'obligatoria al crear' }),
      num('potencia_kw', 'Potencia (kW)', false, 6, 2),
      txt('firmware', 'Firmware', false, 'varchar:20'),
      lista('caja_codigo', 'Caja', false, 'varchar:8', 'cajas_activas', { soloAlAgregar: true, ayuda: 'obligatoria al crear; después se cambia en MovimientosEquipo (ASIGNAR_TOMA)' }),
      ent('posicion_en_caja', 'Posición en la caja', false, 'tinyint', { soloAlAgregar: true, ayuda: 'obligatoria al crear (única por caja)' }),
    ],
  },
  // UmbralesInversor → Umbrales: el inversor se identifica por inversor_num
  Umbrales: {
    tabla: 'Umbrales', edicion: 'H', sp: 'dbo.sp_vx_umbral_inversor_guardar_v2',
    // la fila muestra modelo e inversor a la vez; el SP rechaza los dos juntos → solo viaja el del ámbito
    spSegun: (p) => {
      const ambito = p.find((x) => x[0] === 'ambito')?.[2];
      const fuera = ambito === 'INVERSOR' ? 'modelo_inversor_id' : ambito === 'MODELO' ? 'inversor_num' : null;
      return { sp: 'dbo.sp_vx_umbral_inversor_guardar_v2', params: p.map((x) => (x[0] === fuera ? ([x[0], x[1], null] as typeof x) : x)) };
    },
    campos: [
      { nombre: 'ambito', etiqueta: 'Ámbito', tipo: 'lista', obligatorio: true, sql: 'varchar:8', opciones: LISTA_FIJA(['MODELO', 'INVERSOR']) },
      lista('variable_codigo', 'Variable', true, 'varchar:50', 'variables_cod'),
      lista('modelo_inversor_id', 'Modelo de inversor', false, 'smallint', 'modelos_inversor_id', { ayuda: 'si el ámbito es MODELO' }),
      lista('inversor_num', 'Inversor', false, 'smallint', 'inversores_num', { ayuda: 'si el ámbito es INVERSOR' }),
      num('umbral_min', 'Umbral mínimo', false, 18, 6),
      num('umbral_max', 'Umbral máximo', false, 18, 6),
      { nombre: 'habilitado', etiqueta: 'Habilitado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' },
      num('umbral_paro', 'Umbral de paro', false, 18, 6, 'vacío = solo aviso'),
      num('histeresis', 'Histéresis', false, 18, 6),
    ],
  },
  Sondas: {
    tabla: 'Sondas', edicion: 'VAE', sp: 'dbo.sp_vx_sonda_registrar_v2', porFila: true,
    campos: [
      txt('rom', 'ROM (huella)', true, 'varchar:16', { clave: true, ayuda: '16 caracteres hexadecimales' }),
      txt('alias', 'Alias', false, 'nvarchar:100'),
      { nombre: 'dar_de_baja', etiqueta: 'Dar de baja', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', ayuda: 'en una sonda existente: dar de baja en vez de editar el alias' },
    ],
    // POST: registrar (sin dar_de_baja; el SP no recibe ese campo)
    spSegun: (params) => {
      if (params.find((p) => p[0] === 'dar_de_baja')?.[2] === true) throw new ReglaError(400, 'Una sonda nueva no puede registrarse dada de baja.');
      return { sp: 'dbo.sp_vx_sonda_registrar_v2', params: params.filter((p) => p[0] !== 'dar_de_baja') };
    },
    // PUT: dar_de_baja → sp_vx_sonda_baja_v2 (solo rom); si no → sp_vx_sonda_editar_v2 (rom, alias). La fila nunca se borra
    spEditarSegun: (params) => {
      if (params.find((p) => p[0] === 'dar_de_baja')?.[2] === true) return { sp: 'dbo.sp_vx_sonda_baja_v2', params: params.filter((p) => p[0] === 'rom') };
      return { sp: 'dbo.sp_vx_sonda_editar_v2', params: params.filter((p) => p[0] === 'rom' || p[0] === 'alias') };
    },
  },
  // AsignacionSondaCero + EquipoMotorHistorial + EquipoComponenteHistorial + EquipoRolHistorial + AsignacionBalizaEquipo
  // → AsignacionesEquipo: «objeto» elige el SP.
  //   SONDA: sp_vx_sonda_asignar_v2 / sp_vx_sonda_desasignar_v2 (equipo vacío) · MOTOR: sp_vx_motor_guardar_v2 (codigo = motor, equipo_codigo)
  //   COMPONENTE: sp_vx_componente_guardar_v2 · BALIZA: sp_vx_baliza_asignar_v2 · ROL: sp_vx_equipo_rol_cambiar_v2 (sin AUXILIAR)
  AsignacionesEquipo: {
    tabla: 'AsignacionesEquipo', edicion: 'H', sp: 'dbo.sp_vx_sonda_asignar_v2', plantaUnica: true,
    campos: [
      { nombre: 'objeto', etiqueta: 'Objeto', tipo: 'lista', obligatorio: true, sql: 'varchar:10', opciones: LISTA_FIJA(['SONDA', 'MOTOR', 'COMPONENTE', 'BALIZA', 'ROL']) },
      lista('rom', 'Sonda', false, 'varchar:16', 'sondas_activas', { ayuda: 'objeto SONDA' }),
      lista('motor_codigo', 'Motor', false, 'varchar:30', 'motores', { ayuda: 'objeto MOTOR' }),
      lista('componente_id', 'Pieza', false, 'smallint', 'componentes_activos', { ayuda: 'objeto COMPONENTE' }),
      lista('mac', 'Baliza', false, 'varchar:17', 'balizas_asignables', { ayuda: 'objeto BALIZA' }),
      lista('equipo_codigo', 'Equipo', false, 'varchar:30', 'equipos', { ayuda: 'vacío = desasignar / retirar (SONDA, MOTOR, COMPONENTE, BALIZA); obligatorio en ROL', vacioDesliga: true, nuloDesliga: true }),
      lista('funcion_codigo', 'Función', false, 'varchar:20', 'funciones_motor_activas', { ayuda: 'objeto SONDA' }),
      { nombre: 'rol', etiqueta: 'Rol', tipo: 'lista', obligatorio: false, sql: 'varchar:9', opciones: LISTA_FIJA(['PRINCIPAL', 'RESERVA']), ayuda: 'objeto ROL (el rol AUXILIAR ya no existe)' },
      lista('linea_codigo', 'Sistema', false, 'varchar:30', 'sistemas_cod', { ayuda: 'objeto ROL: vacío = sin sistema' }),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', ayuda: 'objeto SONDA' },
      { nombre: 'confirmar_reemplazo', etiqueta: 'Confirmar reemplazo', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', ayuda: 'objeto BALIZA' },
    ],
    spSegun: (params) => {
      const objeto = valorDe(params, 'objeto');
      const equipo = valorDe(params, 'equipo_codigo');
      if (objeto === 'SONDA') {
        exigir(params, 'rom', 'Sonda');
        if (!hay(equipo)) return { sp: 'dbo.sp_vx_sonda_desasignar_v2', params: pick(params, ['rom']) };
        return { sp: 'dbo.sp_vx_sonda_asignar_v2', params: pick(params, ['rom', 'equipo_codigo', 'funcion_codigo', 'confirmar_traslado']) };
      }
      if (objeto === 'MOTOR') {
        exigir(params, 'motor_codigo', 'Motor');
        return { sp: 'dbo.sp_vx_motor_guardar_v2', params: [...ren(params, 'motor_codigo', 'codigo'), ...pick(params, ['equipo_codigo'])] };
      }
      if (objeto === 'COMPONENTE') {
        exigir(params, 'componente_id', 'Pieza');
        return { sp: 'dbo.sp_vx_componente_guardar_v2', params: pick(params, ['componente_id', 'equipo_codigo']) };
      }
      if (objeto === 'BALIZA') {
        exigir(params, 'mac', 'Baliza');
        return { sp: 'dbo.sp_vx_baliza_asignar_v2', params: pick(params, ['mac', 'equipo_codigo', 'confirmar_reemplazo']) };
      }
      if (objeto === 'ROL') {
        exigir(params, 'equipo_codigo', 'Equipo');
        exigir(params, 'rol', 'Rol');
        return { sp: 'dbo.sp_vx_equipo_rol_cambiar_v2', params: pick(params, ['equipo_codigo', 'rol', 'linea_codigo', 'planta_codigo']) };
      }
      throw new ReglaError(400, 'Objeto: opción no válida.');
    },
  },
  // ───── Mecánico y mantenimiento ─────
  // «tipo_equipo_codigo» = grupo (CERO, MOTOR_TRAMO_CORREA) y «perfil_codigo» = código de TiposEquipo (CERO_SIMPLE…)
  Equipos: {
    tabla: 'Equipos', edicion: 'VAE', sp: 'dbo.sp_vx_equipo_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', false, 'varchar:30', { clave: true, ayuda: 'vacío al agregar = el SP lo genera con el prefijo del tipo' }),
      lista('tipo_equipo_codigo', 'Grupo de equipo', true, 'varchar:30', 'tipos_equipo_grupo', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('perfil_codigo', 'Perfil', false, 'varchar:30', 'perfiles_tipo', { ayuda: 'vacío al agregar = el del SP' }),
      lista('planta_codigo', 'Planta', false, 'varchar:20', 'plantas_cod'),
      lista('sistema_codigo', 'Sistema', false, 'varchar:30', 'sistemas_cod'),
      lista('tramo_codigo', 'Tramo', false, 'varchar:20', 'tramos_cod', { ayuda: 'equipos fijos: obligatorio al crear' }),
      txt('serie', 'Serie', false, 'varchar:50'),
      txt('fabricante', 'Fabricante', false, 'nvarchar:100'),
      txt('modelo', 'Modelo', false, 'nvarchar:100'),
      ent('anio_fabricacion', 'Año de fabricación', false, 'smallint', { min: 1950, max: 2100 }),
      { nombre: 'tiene_postdata', etiqueta: 'Tiene POSTDATA', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      bool('activo', 'Activo'),
      { nombre: 'rol', etiqueta: 'Rol', tipo: 'lista', obligatorio: false, sql: 'varchar:9', opciones: LISTA_FIJA(['PRINCIPAL', 'RESERVA']), soloAlAgregar: true, ayuda: 'solo al agregar; después se cambia en AsignacionesEquipo (objeto ROL)' },
    ],
  },
  Componentes: {
    tabla: 'Componentes', edicion: 'VAE', sp: 'dbo.sp_vx_componente_guardar_v2', idParam: 'componente_id', porFila: true,
    campos: [
      lista('tipo_componente_codigo', 'Tipo de componente (repuesto)', true, 'varchar:30', 'repuestos_cod', { clave: true }),
      txt('serie', 'Serie', false, 'varchar:50', { clave: true, ayuda: 'obligatoria si el tipo es serializado' }),
      txt('descripcion', 'Descripción', false, 'nvarchar:200'),
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['ACTIVO', 'BAJA']), ayuda: 'BAJA retira la pieza de su equipo' },
    ],
  },
  CapacidadFormato: {
    tabla: 'CapacidadFormato', edicion: 'H', sp: 'dbo.sp_vx_capacidad_linea_formato_guardar_v2',
    campos: [
      lista('sistema_id', 'Sistema', true, 'smallint', 'sistemas_activos'),
      lista('formato_id', 'Formato', true, 'int', 'formatos'),
      { ...num('piezas_min', 'Piezas por minuto', true, 7, 2, 'mayor que 0'), min: 0 },
      fecha('vigente_desde', 'Vigente desde', false, 'vacío = hoy'),
    ],
  },
  CalendarioSistemas: {
    tabla: 'CalendarioSistemas', edicion: 'H', sp: 'dbo.sp_vx_calendario_lineas_guardar_v2', fijos: [['origen', sql.VarChar(10), 'MANUAL']],
    campos: [
      lista('sistema_id', 'Sistema', true, 'smallint', 'sistemas_activos'),
      { nombre: 'desde', etiqueta: 'Desde', tipo: 'fecha', obligatorio: true, sql: 'datetime2', fechaColombia: true },
      { nombre: 'hasta', etiqueta: 'Hasta', tipo: 'fecha', obligatorio: false, sql: 'datetime2', fechaColombia: true, ayuda: 'vacío = sin fin; excluido' },
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: true, sql: 'varchar:16', opciones: LISTA_FIJA(['ACTIVA', 'APAGADA_PROGRAMA', 'PARO_PROGRAMADO']) },
    ],
  },
  // Repuestos absorbe TiposComponente y los tipos/perfiles de equipo: generico = código del repuesto genérico, grupo_equipo = grupo de TiposEquipo
  Repuestos: {
    tabla: 'Repuestos', edicion: 'VAE', sp: 'dbo.sp_vx_repuesto_guardar_v2', idParam: 'repuesto_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:150'),
      lista('generico', 'Repuesto genérico', false, 'varchar:30', 'repuestos_cod'),
      txt('unidad', 'Unidad', false, 'varchar:6', { ayuda: 'UND, M, KG…' }),
      lista('grupo_equipo', 'Grupo de equipo', false, 'varchar:30', 'tipos_equipo_grupo'),
      lista('tipo_equipo_num', 'Tipo (perfil) de equipo', false, 'smallint', 'tipos_equipo_num'),
      { nombre: 'es_serializado', etiqueta: 'Serializado', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      txt('codigo_sap', 'Código SAP', false, 'varchar:20'),
      bool('activo', 'Activo'),
    ],
  },
  PlanesMantenimiento: {
    tabla: 'PlanesMantenimiento', edicion: 'VAE', sp: 'dbo.sp_vx_plan_mantenimiento_guardar_v2', idParam: 'plan_id', porFila: true,
    campos: [
      lista('tipo_equipo_num', 'Tipo (perfil) de equipo', false, 'smallint', 'tipos_equipo_num', { soloAlAgregar: true, ayuda: 'exactamente uno: tipo o equipo' }),
      lista('equipo_num', 'Equipo', false, 'smallint', 'equipos_num', { soloAlAgregar: true, ayuda: 'exactamente uno: tipo o equipo' }),
      { nombre: 'base', etiqueta: 'Base', tipo: 'lista', obligatorio: false, sql: 'varchar:10', opciones: LISTA_FIJA(['CALENDARIO', 'HORAS', 'CONDICION']), soloAlAgregar: true },
      ent('cada_dias', 'Cada (días)', false, 'smallint', { ayuda: 'base CALENDARIO' }),
      ent('cada_horas', 'Cada (horas)', false, 'int', { ayuda: 'base HORAS' }),
      lista('variable_num', 'Variable', false, 'smallint', 'variables_num', { ayuda: 'base CONDICION' }),
      num('limite', 'Límite', false, 12, 3, 'base CONDICION'),
      { nombre: 'sentido', etiqueta: 'Sentido', tipo: 'lista', obligatorio: false, sql: 'varchar:5', opciones: LISTA_FIJA(['MAYOR', 'MENOR']), ayuda: 'base CONDICION' },
      ent('duracion_min', 'Duración (min)', false, 'int', { ayuda: 'base CONDICION' }),
      { ...fecha('vigente_desde', 'Vigente desde', false, 'vacío = hoy'), soloAlAgregar: true },
      fecha('vigente_hasta', 'Vigente hasta', false, 'solo al editar'),
    ],
    spSegun: (params) => {
      const dueños = ['tipo_equipo_num', 'equipo_num'].filter((n) => params.find((p) => p[0] === n)?.[2] != null).length;
      if (dueños !== 1) throw new ReglaError(400, 'Indica exactamente uno: tipo de equipo o equipo.');
      return { sp: 'dbo.sp_vx_plan_mantenimiento_guardar_v2', params: params.filter((p) => p[0] !== 'vigente_hasta') };
    },
  },
  CausasParo: {
    tabla: 'CausasParo', edicion: 'VAE', sp: 'dbo.sp_vx_causa_paro_guardar_v2', idParam: 'causa_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      { nombre: 'grupo', etiqueta: 'Grupo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['PRODUCCION', 'CALIDAD', 'MANTENIMIENTO', 'FALLA', 'OPERACION', 'ENERGIA', 'PROGRAMA', 'PENDIENTE']), ayuda: 'obligatorio al crear' },
      { nombre: 'planificado', etiqueta: 'Planificado', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      { nombre: 'es_falla', etiqueta: 'Es falla', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      txt('firma', 'Firma', false, 'nvarchar:300'),
      bool('activo', 'Activo'),
    ],
  },
  Balizas: {
    tabla: 'Balizas', edicion: 'VAE', sp: 'dbo.sp_vx_baliza_guardar_v2', porFila: true,
    campos: [
      txt('mac', 'MAC', true, 'varchar:17', { clave: true, ayuda: '12 hexadecimales, con o sin separadores' }),
      txt('modelo', 'Modelo', false, 'nvarchar:120', { ayuda: 'obligatorio al crear' }),
      txt('pila_tipo', 'Tipo de pila', false, 'varchar:10'),
      fecha('pila_fecha', 'Pila instalada en', false),
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['ACTIVA', 'BAJA']) },
      ent('pila_pct', 'Pila (%)', false, 'tinyint', { min: 0, max: 100 }),
      { nombre: 'es_referencia', etiqueta: 'Es referencia', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'exige una ubicación' },
      lista('ubicacion_id', 'Ubicación', false, 'smallint', 'ubicaciones_id'),
    ],
  },
  // ───── Usuarios y roles ─────
  // Roles: sp_vx_rol_guardar_v2 NO EXISTE todavía (pedir a database). Usuarios: sp_vx_usuario_guardar_v2 NO EXISTE todavía.
  Roles: {
    tabla: 'Roles', edicion: 'VAE', sp: 'dbo.sp_vx_rol_guardar_v2', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:50', { clave: true, ayuda: '3–50: A–Z, 0–9 y _' }),
      txt('nombre', 'Nombre', false, 'nvarchar:100', { ayuda: 'obligatorio al crear' }),
      txt('descripcion', 'Descripción', false, 'nvarchar:500'),
      bool('activo', 'Activo'),
    ],
  },
  // Usuarios absorbe Personal: «ficha» USUARIO edita la cuenta (sp_vx_usuario_guardar_v2, solo editar) y TECNICO
  // edita/agrega al técnico (sp_vx_personal_guardar_v2: personal_codigo, rol_personal, especialidad).
  Usuarios: {
    tabla: 'Usuarios', edicion: 'VAE', sp: 'dbo.sp_vx_usuario_guardar_v2', porFila: true,
    campos: [
      { nombre: 'ficha', etiqueta: 'Ficha', tipo: 'lista', obligatorio: true, sql: 'varchar:8', opciones: LISTA_FIJA(['USUARIO', 'TECNICO']), porDefecto: 'USUARIO', ayuda: 'USUARIO: datos de la cuenta (solo editar) · TECNICO: técnico de mantenimiento (agregar o editar)' },
      txt('username', 'Usuario', false, 'varchar:50', { clave: true, ayuda: 'no se cambia' }),
      txt('nombre', 'Nombre', false, 'nvarchar:100'),
      txt('email', 'Correo', false, 'nvarchar:150', { vacioDesliga: true, ayuda: 'vacío = quitar el correo' }),
      lista('rol_codigo', 'Rol', false, 'varchar:50', 'roles_activos', { ayuda: 'el usuario queda con este único rol' }),
      txt('personal_codigo', 'Código de técnico', false, 'varchar:20', { clave: true, ayuda: 'TEC-nn (ficha TECNICO)' }),
      lista('rol_personal', 'Rol de técnico', false, 'varchar:30', 'cat:ROL_PERSONAL', { ayuda: 'ficha TECNICO; obligatorio al crear' }),
      lista('especialidad', 'Especialidad', false, 'varchar:30', 'cat:ESPECIALIDAD', { ayuda: 'ficha TECNICO' }),
      { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
    spSegun: (params) => {
      if (valorDe(params, 'ficha') !== 'TECNICO') throw new ReglaError(405, 'Los usuarios se crean en Administración › Usuarios; aquí solo se agregan técnicos (ficha TECNICO).');
      exigir(params, 'personal_codigo', 'Código de técnico');
      return { sp: 'dbo.sp_vx_personal_guardar_v2', params: [...ren(params, 'personal_codigo', 'codigo'), ...ren(params, 'rol_personal', 'rol'), ...pick(params, ['especialidad', 'activo'])] };
    },
    spEditarSegun: (params) => {
      if (valorDe(params, 'ficha') === 'TECNICO') {
        exigir(params, 'personal_codigo', 'Código de técnico');
        return { sp: 'dbo.sp_vx_personal_guardar_v2', params: [...ren(params, 'personal_codigo', 'codigo'), ...ren(params, 'rol_personal', 'rol'), ...pick(params, ['especialidad', 'activo'])] };
      }
      return { sp: 'dbo.sp_vx_usuario_guardar_v2', params: pick(params, ['username', 'nombre', 'email', 'rol_codigo', 'activo']) };
    },
  },
  // ───── Producción: sp_vx_producto_guardar_v2 NO EXISTE todavía (v2.ProduccionProductos solo guarda nombre y activo) ─────
  ProduccionProductos: {
    tabla: 'ProduccionProductos', edicion: 'VAE', sp: 'dbo.sp_vx_producto_guardar_v2', idParam: 'producto_id', porFila: true,
    campos: [
      txt('nombre', 'Nombre', false, 'nvarchar:100', { ayuda: 'obligatorio al crear; único' }),
      { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
  },
  ProduccionFormatos: {
    tabla: 'ProduccionFormatos', edicion: 'VAE', sp: 'dbo.sp_vx_formato_guardar_v2', idParam: 'formato_id', porFila: true,
    campos: [
      ent('ancho_cm', 'Ancho (cm)', false, 'smallint', { min: 1, max: 999, ayuda: '1–999; obligatorio al crear' }),
      ent('largo_cm', 'Largo (cm)', false, 'smallint', { min: 1, max: 999, ayuda: '1–999; obligatorio al crear' }),
    ],
  },
};

const GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const vacio = (v: unknown) => v === undefined || v === null || (typeof v === 'string' && v.trim() === '');

function tipoSql(spec: string): sql.ISqlType {
  const [t, a, b] = spec.split(':');
  switch (t) {
    case 'int': return sql.Int();
    case 'tinyint': return sql.TinyInt();
    case 'smallint': return sql.SmallInt();
    case 'guid': return sql.UniqueIdentifier();
    case 'bit': return sql.Bit();
    case 'date': return sql.Date();
    case 'datetime2': return sql.DateTime2(0);
    case 'varchar': return sql.VarChar(Number(a));
    case 'nvarchar': return sql.NVarChar(Number(a));
    default: return sql.Decimal(Number(a), Number(b));
  }
}

/** Convierte y valida un valor; lanza ReglaError 400 con el nombre en español del campo */
function convertir(c: CampoDef, v: unknown): unknown {
  const [t, a, b] = c.sql.split(':');
  const malo = (m: string) => new ReglaError(400, `${c.etiqueta}: ${m}`);
  if (c.tipo === 'booleano') {
    if (typeof v === 'boolean') return v;
    if (v === 'true' || v === 1) return true;
    if (v === 'false' || v === 0) return false;
    throw malo('debe ser sí o no.');
  }
  if (c.tipo === 'numero' && t === 'int') {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    const mn = c.min ?? 0, mx = c.max ?? 2147483647;
    if (!Number.isInteger(n) || n < mn || n > mx) throw malo(`debe ser un entero entre ${mn} y ${mx}.`);
    return n;
  }
  if (c.tipo === 'numero' && (t === 'tinyint' || t === 'smallint')) {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    const mn = c.min ?? 0, mx = c.max ?? (t === 'tinyint' ? 255 : 32767);
    if (!Number.isInteger(n) || n < mn || n > mx) throw malo(`debe ser un entero entre ${mn} y ${mx}.`);
    return n;
  }
  if (c.tipo === 'numero') {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    if (!Number.isFinite(n)) throw malo('debe ser un número.');
    if (c.min !== undefined && n <= c.min) throw malo(`debe ser mayor que ${c.min}.`);
    if (Math.abs(n) >= 10 ** (Number(a) - Number(b))) throw malo('el número es demasiado grande.');
    return n;
  }
  if (c.tipo === 'fecha') {
    const s = typeof v === 'string' ? v.trim() : '';
    const d = /^\d{4}-\d{2}-\d{2}$/.test(s) ? new Date(`${s}T00:00:00Z`) : null;
    if (!d || Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) throw malo("debe ser una fecha 'AAAA-MM-DD'.");
    return c.fechaColombia ? new Date(`${s}T05:00:00Z`) : d;
  }
  const s = typeof v === 'string' ? v.trim() : typeof v === 'number' ? String(v) : '';
  if (!s) throw malo('valor no válido.');
  if (c.tipo === 'lista' && c.opciones && !c.opciones.some((o) => o.valor === s)) throw malo('opción no válida.');
  if (t === 'guid') { if (!GUID.test(s)) throw malo('opción no válida.'); return s; }
  if (t === 'int') { if (!/^\d{1,9}$/.test(s)) throw malo('opción no válida.'); return Number(s); }
  if (t === 'smallint' || t === 'tinyint') { if (!/^\d{1,5}$/.test(s) || Number(s) > (t === 'tinyint' ? 255 : 32767)) throw malo('opción no válida.'); return Number(s); }
  if ((t === 'varchar' || t === 'nvarchar') && s.length > Number(a)) throw malo(`es demasiado largo (máximo ${a} caracteres).`);
  return s;
}

/** Valida una fila contra la definición y arma los parámetros del SP (sin actor, ip ni motivo) */
export function validarFilaTabla(def: FormularioDef, valores: unknown, modo?: 'agregar' | 'editar'): Parametro[] {
  if (valores === null || typeof valores !== 'object' || Array.isArray(valores)) throw new ReglaError(400, 'La fila no es válida.');
  const v = valores as ValoresFila;
  const conocidos = new Set(def.campos.map((c) => c.nombre));
  const raro = Object.keys(v).find((k) => !conocidos.has(k));
  if (raro) throw new ReglaError(400, `Campo desconocido: ${raro}.`);
  const out: Parametro[] = [];
  for (const c of def.campos) {
    if ((modo === 'editar' && c.soloAlAgregar) || (modo === 'agregar' && c.soloAlEditar)) continue;
    let crudo: unknown = v[c.nombre];
    if (c.marcaModelo) {
      if (vacio(crudo)) throw new ReglaError(400, `${c.etiqueta}: es obligatorio.`);
      const partes = typeof crudo === 'string' ? crudo.split('|') : [];
      const [marca, modelo] = partes.map((x) => x.trim());
      if (partes.length !== 2 || !marca || !modelo) throw new ReglaError(400, `${c.etiqueta}: debe ser «marca|modelo».`);
      if (marca.length > 60 || modelo.length > 60) throw new ReglaError(400, `${c.etiqueta}: es demasiado largo (máximo 60 caracteres por parte).`);
      out.push(['marca', sql.NVarChar(60), marca], ['modelo', sql.NVarChar(60), modelo]);
      continue;
    }
    if (vacio(crudo)) {
      if (c.porDefecto != null) crudo = c.porDefecto;
      else if (c.obligatorio) throw new ReglaError(400, `${c.etiqueta}: es obligatorio.`);
      else if (c.vacioValor !== undefined && typeof crudo === 'string') { out.push([c.nombre, tipoSql(c.sql), c.vacioValor]); continue; }
      else if (c.vacioDesliga && (typeof crudo === 'string' || c.nuloDesliga)) { out.push([c.nombre, tipoSql(c.sql), '']); continue; }
      else { out.push([c.nombre, tipoSql(c.sql), null]); continue; }
    }
    out.push([c.nombre, tipoSql(c.sql), convertir(c, crudo)]);
  }
  return out;
}

/** Motivo: trim ≥ 10 y ≤ 300 */
export function validarMotivo(m: unknown): string {
  const motivo = typeof m === 'string' ? m.trim() : '';
  if (motivo.length < 10) throw new ReglaError(400, 'El motivo debe tener al menos 10 caracteres.');
  if (motivo.length > 300) throw new ReglaError(400, 'El motivo es demasiado largo (máximo 300 caracteres).');
  return motivo;
}
